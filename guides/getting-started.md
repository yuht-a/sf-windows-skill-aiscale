# 第一篇：原理篇

## 1.1 整体架构

```
┌──────────────────────────────────────────────────────────────────┐
│                          收银机                                    │
│  ┌──────────────┐   TCP Socket(5566)/HTTP(5567)   ┌───────────┐ │
│  │  收银软件     │ ◄─────────────────────────────► │SFScale    │ │
│  │  (你的软件)   │      cmd=100  初始化AI           │Plugin.exe │ │
│  │              │      cmd=200  识别请求/结果       │           │ │
│  │              │      cmd=201  确认(反馈学习)      │           │ │
│  │              │      cmd=101  重量变化通知        │           │ │
│  └──────┬───────┘                                  └───────────┘ │
│         │                                                        │
│         │ 串口(COM)                              AI摄像头        │
│  ┌──────┴───────┐                            ──► 自动检测识别   │
│  │  电子秤       │                                               │
│  │  (OS2协议)   │                                               │
│  └──────────────┘                                               │
└──────────────────────────────────────────────────────────────────┘
```

食方AI秤服务（SFScalePlugin.exe）是一个运行在收银机上的独立程序，通过 AI 摄像头自动识别商品。收银软件通过 TCP Socket 或 HTTP 与服务通信，完成AI初始化、商品识别、反馈学习、重量触发等操作。

## 1.2 两种通信方式

| | TCP Socket（推荐） | HTTP |
|---|---|---|
| **地址** | `127.0.0.1:5566` | `http://127.0.0.1:5567/cmd/` |
| **自动触发端口** | `127.0.0.1:5533`（广播重量触发） | 不支持 |
| **消息帧格式** | `FEEE_{JSON}_EEEF` | POST JSON Body |
| **初始化** | ✅ 连接Socket后发INITAI | ✅ POST INITAI |
| **识别** | ✅ 发请求→收响应 | ✅ POST→响应 |
| **重量触发** | ✅ 5533端口自动推送识别结果 | ❌ 不支持 |
| **实时性** | 高（长连接+广播） | 低（请求-响应） |
| **适用场景** | 正式使用（含自动触发） | 简单对接/测试 |

**推荐使用 TCP Socket 方式**，因为：
1. 5533端口的广播机制支持重量变化自动触发识别
2. 长连接通信效率更高
3. 支持服务端主动推送

## 1.3 消息帧格式（TCP Socket）

TCP Socket 通信使用 `FEEE_` 前缀和 `_EEEF` 后缀来界定消息边界：

```
发送：FEEE_{"cmd":200,"topK":5}_EEEF
接收：FEEE_{"cmd":200,"status":0,"requestId":"xxx","data":[...]}_EEEF
```

**注意：** 必须处理粘包/拆包问题！一次 `Receive` 可能包含多个完整帧或半个帧。

### 粘包处理策略

```
接收数据 → 查找 FEEE_ 开头 → 查找 _EEEF 结尾
  ├── 找到完整帧 → 解析JSON → 处理
  └── 未找到 → 缓存数据，等待下次Receive拼接
```

## 1.4 命令分类

### 初始化类
| cmd | 名称 | 说明 |
|-----|------|------|
| 100 | INITAI | 初始化AI服务，传入appAuth |
| 203 | ISACTIVE | 检测激活状态 |
| 202 | ACTIVE | 激活设备 |
| 208 | DEACTIVATE | 解绑设备 |
| 209 | VERSION | 查询版本号 |
| 223 | DEVICESTATUS | 设备状态 |

### 识别类
| cmd | 名称 | 说明 |
|-----|------|------|
| 200 | RECOGNIZE | 识别商品，返回TopK结果 |
| 201 | CONFIRM | 确认识别结果（反馈学习） |
| 101 | WEIGHTCHANGED | 通知重量变化（触发自动识别） |

### 学习数据管理类
| cmd | 名称 | 说明 |
|-----|------|------|
| 207 | REMOVEFEATURE | 清除学习特征 |
| 211 | EXPORTFTDB | 导出学习文件(.sfd) |
| 212 | IMPORTFTDB | 导入学习文件(.sfd) |
| 216 | LEARN | 主动学习（图片文件） |
| 217 | CLEAN | 特征清理 |
| 227 | LANPULLDATA | 局域网同步学习数据 |

### 商品管理类
| cmd | 名称 | 说明 |
|-----|------|------|
| 220 | UPDATEPRODS | 同步商品信息（匹配基础库） |
| 221 | ALLPRODUCTS | 获取所有学习过的商品 |
| 213 | PRODSAMPLE | 获取商品示例图片 |
| 224 | PRODSAMPLELINKS | 批量获取商品图片链接 |
| 231 | UPLOADPRODUT | 上传商品列表（防损用） |

### 摄像头与标定类
| cmd | 名称 | 说明 |
|-----|------|------|
| 204 | GETONEPIC | 获取当前摄像头图片 |
| 205 | SETAREA | 设置标定范围（矩形） |
| 206 | GETAREA | 获取标定范围（矩形） |
| 214 | SETAREA2 | 设置标定范围（4点） |
| 215 | GETAREA2 | 获取标定范围（4点） |
| 210 | INITCAMERA | 初始化摄像头 |
| 218 | CAMERALIST | 获取摄像头列表 |
| 225 | GETAIUSEDCARMEAINFO | 获取AI使用的摄像头信息 |

### 防损类
| cmd | 名称 | 说明 |
|-----|------|------|
| 228 | SETIMGAEMATCHMODE | 设置图像匹配模式 |
| 229 | OPENLOSSPREVENT | 开启/关闭防损模式 |
| 230 | LOSSPREVENTPRODUCT | 防损商品确认 |

### 其他
| cmd | 名称 | 说明 |
|-----|------|------|
| 102 | SHOWACITVEWND | 显示激活窗口 |
| 103 | SHOWOPTIONWND | 显示设置窗口 |
| 219 | QUIT | 退出服务 |
| 222 | SETPARAM | 修改算法参数 |
| 226 | ADDAUTORUN | 添加开机自启 |

## 1.5 核心业务流程图

### 流程一：手动识别

```
启动 → 创建 SFAIHelper(appAuth, exePath)
  │
  ├─ initAI()
  │    ├─ 检查SFScalePlugin.exe是否运行 → 没运行则启动
  │    ├─ 连接 127.0.0.1:5566
  │    ├─ 连接失败 → 杀进程 → 重启 → 重连
  │    ├─ 发送 cmd=209 (VERSION)
  │    ├─ 发送 cmd=203 (ISACTIVE)
  │    └─ 发送 cmd=100 (INITAI) {appAuth, withPic, enableBaseLib}
  │
  └─ 收银循环：
       │
       ├─ 顾客放商品到秤上
       ├─ recongnize(5) → 发送 cmd=200
       │       │
       │       ├─ 收到响应 → data[] 包含Top5识别结果
       │       ├─ 记录 requestId
       │       └─ 识别图片保存到 %TEMP%/sf_rec_tmp.jpg
       │
       ├─ 收银员选择正确商品
       ├─ confirm(code, name) → 发送 cmd=201 {requestId, data:{code,name}}
       │       └─ 反馈学习完成，AI越来越准
       │
       └─ 循环 ↓
```

### 流程二：电子秤自动触发识别

```
启动 → initAI() 成功
  │
  ├─ 开启电子秤串口读取
  │    └─ 重量变化 → notifyAIWeightChange(weight)
  │         └─ 通过5533端口发送 cmd=101
  │
  ├─ 监听5533端口广播
  │    └─ 收到 cmd=200 (RECOGNIZE) 响应
  │         ├─ 自动识别结果
  │         └─ 收银员确认 → confirm()
  │
  └─ 循环 ↓
```

### 流程三：首次部署 — 匹配基础库

```
initAI() 成功
  │
  └─ matchBasicModel(products) → cmd=220 {reset:false, data:[{code,name}...]}
       └─ 将收银软件的商品列表同步给AI服务
            └─ AI自动匹配内置基础库中的商品特征
                 └─ 匹配到的商品无需再学习即可识别
```

## 1.6 识别结果处理

识别结果（cmd=200）的响应格式：

```json
{
  "cmd": 200,
  "status": 0,
  "requestId": "xxxxxxxx",
  "data": [
    {"code": "1001", "name": "苹果", "confidence": 0.95},
    {"code": "1002", "name": "梨子", "confidence": 0.03},
    ...
  ]
}
```

**处理逻辑：**
```
收到 cmd=200 响应 →
  ├── 记录 requestId（confirm时需要）
  ├── 展示Top5结果供收银员选择
  ├── 读取 %TEMP%/sf_rec_tmp.jpg 显示识别图片
  └── 收银员选择后 → confirm(selectedCode, selectedName)
```

**status字段：**
| status | 含义 |
|--------|------|
| 0 | 请求成功 |
| 非0 | 请求失败 |
