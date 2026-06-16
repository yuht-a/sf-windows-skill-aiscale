# 第二篇：注意点

## 2.1 消息帧格式（⚠️ TCP Socket必须遵守）

### 帧结构

所有TCP Socket通信的消息必须使用 `FEEE_` 前缀和 `_EEEF` 后缀包裹JSON：

```
FEEE_{"cmd":200,"topK":5}_EEEF
```

### 发送消息

```csharp
string json = JsonConvert.SerializeObject(cmdObj);
string frame = "FEEE_" + json + "_EEEF";
byte[] data = Encoding.UTF8.GetBytes(frame);
socket.Send(data);
```

### 接收消息 — 粘包/拆包处理

**这是TCP Socket对接中最容易出bug的地方！**

一次 `Receive` 可能收到：
- 一个完整帧：`FEEE_{...}_EEEF`
- 多个帧粘在一起：`FEEE_{...}_EEEFFEEE_{...}_EEEF`
- 半个帧：`FEEE_{...`（下次Receive才有结尾）

**处理策略：**

```csharp
// 1. 缓存接收数据
List<byte> buffer = new List<byte>();

// 2. 每次Receive追加到buffer
byte[] recv = new byte[2048];
int len = socket.Receive(recv);
buffer.AddRange(recv.Take(len));

// 3. 循环提取完整帧
while (true)
{
    // 查找 FEEE_ 开头
    int start = FindPrefix(buffer);
    if (start < 0) break; // 没有完整帧头，等待更多数据

    // 查找 _EEEF 结尾
    int end = FindSuffix(buffer, start);
    if (end < 0) break; // 没有完整帧尾，等待更多数据

    // 提取JSON
    string json = Encoding.UTF8.GetString(
        buffer.Skip(start + 5).Take(end - start - 5 - 5).ToArray());
    JObject obj = JsonConvert.DeserializeObject<JObject>(json);

    // 移除已处理的数据
    buffer.RemoveRange(0, end + 5);

    // 处理消息
    HandleMessage(obj);
}
```

---

## 2.2 appAuth（⚠️ 必须联系食方获取）

`appAuth` 是食方分配给每个客户的授权码，用于初始化AI服务时验证身份。

```csharp
// 初始化时必须传入
JObject obj = new JObject();
obj["cmd"] = 100;
obj["appAuth"] = "SEx6Z3NhWGhaQ0hYS2toWjFmcTZvRTd2SjgyTWZYUUU6VVZTdmJoenNNVndLdmdMZzhJaEZPemNLWmpOUkZBNGI=";
obj["withPic"] = false;
obj["enableBaseLib"] = false;
```

**重要参数说明：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `appAuth` | string | 授权码，联系食方获取 |
| `withPic` | bool | 是否在识别结果中返回图片base64（建议false，图片从临时文件读取） |
| `enableBaseLib` | bool | 是否启用基础库匹配（建议首次开启，后续可关闭） |
| `systemTrayVisible` | bool | 是否显示系统托盘图标 |

---

## 2.3 requestId 机制（⚠️ confirm必须携带）

识别请求（cmd=200）的响应中包含 `requestId`，**confirm（cmd=201）时必须携带此ID**：

```
1. recongnize(5) → 收到响应 → 记录 requestId
2. 用户选择商品 → confirm(code, name) → 发送 {cmd:201, requestId: "xxx", data:{code, name}}
3. 清空 requestId
```

**如果没有 requestId 就调用 confirm，反馈学习不会生效！**

---

## 2.4 识别图片获取

识别成功后，AI服务会将当前摄像头画面保存到系统临时目录：

```
路径：{系统临时目录}/sf_rec_tmp.jpg
C#获取：Path.GetTempPath() + "sf_rec_tmp.jpg"
Node.js获取：os.tmpdir() + "/sf_rec_tmp.jpg"
```

**注意：** 每次识别都会覆盖此文件，需要在收到识别结果后立即读取。

---

## 2.5 进程管理

### 检查SFScalePlugin.exe是否运行

```csharp
// C#
Process[] processes = Process.GetProcessesByName("SFScalePlugin");
bool isRunning = processes.Length > 0;
```

```javascript
// Node.js
const { spawn } = require('child_process');
const cmd = spawn('tasklist', ['/FI', 'IMAGENAME eq SFScalePlugin.exe']);
```

### 启动SFScalePlugin.exe

```csharp
Process process = new Process();
process.StartInfo.FileName = exePath;
process.Start();
Thread.Sleep(3000); // 等待3秒让服务启动
```

### 杀死进程（连接失败时）

```csharp
Process[] processes = Process.GetProcessesByName("SFScalePlugin");
foreach (Process p in processes) p.Kill();
```

### 连接失败恢复策略

```
tryConnecting(10) 失败
  ↓
killProcess() → 杀死SFScalePlugin.exe
  ↓
重新启动SFScalePlugin.exe → Sleep(3000)
  ↓
tryConnecting(10) → 再次尝试连接
  ↓
仍然失败 → 返回false，提示用户检查
```

---

## 2.6 5533端口 — 自动触发识别

5533端口是AI服务的广播端口，用于重量变化自动触发识别：

```
收银软件 → 5533端口 → 发送 cmd=101 {weight: xxx}
AI服务 → 5533端口 → 广播 cmd=200 识别结果
```

**使用场景：** 电子秤重量稳定后，收银软件通知AI服务重量变化，AI服务自动识别并广播结果。

**注意：** `notifyAIWeightChange` 使用独立的Socket连接到5533端口，与5566端口的命令Socket分开。

---

## 2.7 基础库匹配（首次部署必做）

`matchBasicModel`（cmd=220）将收银软件的商品列表同步给AI服务，AI自动匹配内置基础库中的商品特征：

```csharp
Dictionary<string, string> products = new Dictionary<string, string>();
products.Add("1001", "苹果");
products.Add("1002", "梨子");
products.Add("1003", "香蕉");
helper.matchBasicModel(products);
```

- `reset: false` — 追加模式，不清除已有匹配
- `reset: true` — 重置模式，清除后重新匹配
- **首次部署时调用一次即可**，后续新增商品时可以增量调用

---

## 2.8 学习数据管理

### 导出学习数据

```csharp
helper.exportLearnData("D:/backup/");
// 生成 .sfd 文件到指定目录
```

### 导入学习数据

```csharp
helper.importLearnData("D:/backup/xxx.sfd");
// 从 .sfd 文件恢复学习数据
```

### 清除学习数据

```csharp
helper.cleanLearnData("1001");  // 清除指定商品
helper.cleanLearnData();         // 清除所有
```

### 局域网同步

```csharp
helper.LanSyncLearnData("192.168.10.104");
// 从局域网内另一台已学习的机器同步数据
```

---

## 2.9 HTTP方式注意事项

HTTP方式通过 `POST http://127.0.0.1:5567/cmd/` 发送JSON命令：

```csharp
// HTTP请求
string url = "http://127.0.0.1:5567/cmd/";
string json = JsonConvert.SerializeObject(cmdObj);
byte[] data = Encoding.UTF8.GetBytes(json);

HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
request.Method = "POST";
request.ContentType = "application/json; charset=UTF-8";
request.ContentLength = data.Length;

Stream stream = request.GetRequestStream();
stream.Write(data, 0, data.Length);
stream.Close();

HttpWebResponse response = (HttpWebResponse)request.GetResponse();
StreamReader reader = new StreamReader(response.GetResponseStream(), Encoding.UTF8);
string result = reader.ReadToEnd();
```

**HTTP方式限制：**
- 不支持5533端口的自动触发识别
- 不支持 `notifyAIWeightChange`
- 每次请求都是独立的HTTP连接
- 适合简单对接场景

---

## 2.10 两种SDK对接模式

SDK提供两种对接模式：

### 模式一：内置算法SDK（本Skill主要内容）

- 通信方式：TCP Socket (5566) / HTTP (5567)
- 可执行文件：`SFScalePlugin.exe`
- 特点：完全控制识别流程，支持重量触发

### 模式二：插件SDK

- 通信方式：WebSocket (6588/6589) / HTTP (6567)
- 可执行文件：`SFScalePlugin.exe`（插件模式）
- 特点：插件独立运行，收银软件通过WebSocket同步商品和接收识别结果
- 适用于社餐场景（详见 sf-windows-skill-aidish）
