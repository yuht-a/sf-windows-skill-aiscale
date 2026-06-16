# 内置算法 SDK API 接口参考

## 通用格式

### TCP Socket 请求

```
FEEE_{"cmd": int, ...其他参数}_EEEF
```

### TCP Socket 响应

```
FEEE_{"cmd": int, "status": int, ...其他字段}_EEEF
```

### HTTP 请求

```
POST http://127.0.0.1:5567/cmd/
Content-Type: application/json

{"cmd": int, ...其他参数}
```

### HTTP 响应

```json
{"cmd": int, "status": int, ...其他字段}
```

### status 字段

| status | 含义 |
|--------|------|
| 0 | 成功 |
| 非0 | 失败 |

---

## cmd=100 — 初始化AI服务

**必须首先调用此命令，否则其他命令不可用。**

**请求：**
```json
{
  "cmd": 100,
  "withPic": false,
  "appAuth": "授权码(string, 联系食方获取)",
  "enableBaseLib": false,
  "systemTrayVisible": true
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `withPic` | bool | ❌ | 是否在识别结果中返回图片base64（建议false） |
| `appAuth` | string | ✅ | 授权码，防止激活码授权问题 |
| `enableBaseLib` | bool | ❌ | 是否启用基础库匹配 |
| `systemTrayVisible` | bool | ❌ | 是否显示系统托盘图标 |

**响应：**
```json
{"cmd": 100, "status": 0}
```

---

## cmd=101 — 通知重量变化

通过5533端口发送，不需要等待回包。AI服务收到后自动识别。

**请求：**
```json
{
  "cmd": 101,
  "weight": 1.234
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `weight` | double | ✅ | 当前重量（kg） |

**响应：** 无直接响应。AI服务识别完成后通过5533端口广播 cmd=200 结果。

---

## cmd=102 — 显示激活窗口

**请求：**
```json
{"cmd": 102}
```

**响应：**
```json
{"cmd": 102, "status": 0}
```

---

## cmd=103 — 显示设置窗口

**请求：**
```json
{
  "cmd": 103,
  "ShowActivateInfo": true,
  "ShowCameraInfo": true,
  "ShowTriggerInfo": false,
  "ShowFuncInfo": false
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `ShowActivateInfo` | bool | ❌ | 显示激活信息页 |
| `ShowCameraInfo` | bool | ❌ | 显示摄像头信息页 |
| `ShowTriggerInfo` | bool | ❌ | 显示触发设置页 |
| `ShowFuncInfo` | bool | ❌ | 显示功能设置页 |

**响应：**
```json
{"cmd": 103, "status": 0}
```

---

## cmd=200 — 识别商品

**这是整个方案的核心命令。**

**请求：**
```json
{
  "cmd": 200,
  "topK": 5
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `topK` | int | ✅ | 返回TopK识别结果（通常5） |
| `img` | string | ❌ | 图片base64（用于图片识别，不传则用摄像头实时画面） |

**响应：**
```json
{
  "cmd": 200,
  "status": 0,
  "requestId": "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
  "data": [
    {"code": "1001", "name": "苹果", "confidence": 0.95},
    {"code": "1002", "name": "梨子", "confidence": 0.03},
    {"code": "1003", "name": "香蕉", "confidence": 0.01},
    {"code": "", "name": "未知", "confidence": 0.005},
    {"code": "", "name": "未知", "confidence": 0.003}
  ]
}
```

| 字段 | 类型 | 说明 |
|------|------|------|
| `requestId` | string | 请求ID，confirm时必须携带 |
| `data` | array | TopK识别结果 |
| `data[].code` | string | 商品编码 |
| `data[].name` | string | 商品名称 |
| `data[].confidence` | double | 置信度（0~1） |

**识别图片：** 识别成功后，当前摄像头画面保存到 `%TEMP%/sf_rec_tmp.jpg`。

---

## cmd=201 — 反馈学习（确认）

用户选择正确商品后调用，AI根据反馈学习提升识别准确率。

**请求：**
```json
{
  "cmd": 201,
  "requestId": "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx",
  "data": {
    "code": "1001",
    "name": "苹果"
  }
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `requestId` | string | ✅ | 识别结果中的requestId |
| `data.code` | string | ✅ | 商品编码 |
| `data.name` | string | ✅ | 商品名称 |

**响应：**
```json
{"cmd": 201, "status": 0}
```

---

## cmd=202 — 激活设备

**请求：**
```json
{
  "cmd": 202,
  "data": {
    "merchant": "商户名称",
    "shopName": "门店名称",
    "posNo": "POS编号",
    "license": "授权码",
    "customInfo": "自定义信息"
  }
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `data.merchant` | string | ❌ | 商户名称（默认"Default"） |
| `data.shopName` | string | ❌ | 门店名称（默认"Default"） |
| `data.posNo` | string | ❌ | POS编号（默认"Default"） |
| `data.license` | string | ✅ | 授权码 |
| `data.customInfo` | string | ❌ | 自定义信息 |

**响应：**
```json
{"cmd": 202, "status": 0}
```

---

## cmd=203 — 检测激活状态

**请求：**
```json
{"cmd": 203}
```

**响应：**
```json
{"cmd": 203, "status": 0, "status": 0}
```

| 字段 | 说明 |
|------|------|
| `status` | 0=已激活，非0=未激活 |

---

## cmd=204 — 获取当前摄像头图片

服务接管摄像头时有效。

**请求：**
```json
{"cmd": 204}
```

**响应：**
```json
{"cmd": 204, "status": 0, "img": "data:image/jpeg;base64,..."}
```

---

## cmd=205 — 设置标定范围（矩形）

**请求：**
```json
{
  "cmd": 205,
  "data": {"x": 100, "y": 100, "width": 400, "height": 300}
}
```

---

## cmd=206 — 获取标定范围（矩形）

**请求：**
```json
{"cmd": 206}
```

**响应：**
```json
{"cmd": 206, "status": 0, "data": {"x": 100, "y": 100, "width": 400, "height": 300}}
```

---

## cmd=207 — 清除学习特征

**请求：**
```json
{
  "cmd": 207,
  "code": "1001"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `code` | string | ❌ | 商品编码，不传则清除全部 |

**响应：**
```json
{"cmd": 207, "status": 0}
```

---

## cmd=208 — 解绑设备

**请求：**
```json
{"cmd": 208}
```

**响应：**
```json
{"cmd": 208, "status": 0}
```

---

## cmd=209 — 查询版本号

**请求：**
```json
{"cmd": 209}
```

**响应：**
```json
{"cmd": 209, "status": 0, "ver": "4.5.0.655"}
```

---

## cmd=210 — 初始化摄像头

**请求：**
```json
{
  "cmd": 210,
  "cameraId": 0
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `cameraId` | int | ❌ | 摄像头索引（默认0） |

---

## cmd=211 — 导出学习文件

**请求：**
```json
{
  "cmd": 211,
  "outputDir": "D:/backup/"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `outputDir` | string | ✅ | 导出目录路径 |

**响应：**
```json
{"cmd": 211, "status": 0}
```

导出文件格式：`.sfd`

---

## cmd=212 — 导入学习文件

**请求：**
```json
{
  "cmd": 212,
  "file": "D:/backup/xxx.sfd"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `file` | string | ✅ | 导入文件路径(.sfd) |

**响应：**
```json
{"cmd": 212, "status": 0}
```

---

## cmd=213 — 获取商品示例图片

**请求：**
```json
{
  "cmd": 213,
  "code": "1001"
}
```

---

## cmd=214 — 设置标定范围（4点）

**请求：**
```json
{
  "cmd": 214,
  "data": {
    "p1": {"x": 100, "y": 100},
    "p2": {"x": 500, "y": 100},
    "p3": {"x": 500, "y": 400},
    "p4": {"x": 100, "y": 400}
  }
}
```

---

## cmd=215 — 获取标定范围（4点）

**请求：**
```json
{"cmd": 215}
```

---

## cmd=216 — 主动学习（图片文件）

**请求：**
```json
{
  "cmd": 216,
  "code": "1001",
  "name": "苹果",
  "imageFile": "C:/images/apple.jpg"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `code` | string | ✅ | 商品编码 |
| `name` | string | ✅ | 商品名称 |
| `imageFile` | string | ✅ | 图片文件路径（必须存在） |

**响应：**
```json
{"cmd": 216, "status": 0}
```

---

## cmd=217 — 特征清理

**请求：**
```json
{
  "cmd": 217,
  "code": "1001"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `code` | string | ❌ | 商品编码，不传则清理全部 |

---

## cmd=218 — 获取摄像头列表

**请求：**
```json
{"cmd": 218}
```

**响应：**
```json
{"cmd": 218, "status": 0, "data": ["摄像头1", "摄像头2"]}
```

---

## cmd=219 — 退出服务

**请求：**
```json
{"cmd": 219}
```

---

## cmd=220 — 同步商品信息（匹配基础库）

将收银软件的商品列表同步给AI服务，AI自动匹配内置基础库中的商品特征。

**请求：**
```json
{
  "cmd": 220,
  "reset": false,
  "data": [
    {"code": "1001", "name": "苹果"},
    {"code": "1002", "name": "梨子"},
    {"code": "1003", "name": "香蕉"}
  ]
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `reset` | bool | ❌ | true=重置后匹配，false=追加匹配 |
| `data` | array | ✅ | 商品列表 |
| `data[].code` | string | ✅ | 商品编码 |
| `data[].name` | string | ✅ | 商品名称 |

**响应：**
```json
{"cmd": 220, "status": 0}
```

---

## cmd=221 — 获取所有学习过的商品

**请求：**
```json
{"cmd": 221}
```

**响应：**
```json
{
  "cmd": 221,
  "status": 0,
  "data": [
    {"code": "1001", "name": "苹果"},
    {"code": "1002", "name": "梨子"}
  ]
}
```

---

## cmd=222 — 修改算法参数

**请求：**
```json
{
  "cmd": 222,
  "param": "参数名",
  "value": "参数值"
}
```

---

## cmd=223 — 设备状态

**请求：**
```json
{"cmd": 223}
```

---

## cmd=224 — 批量获取商品图片链接

**请求：**
```json
{
  "cmd": 224,
  "name": "苹果;梨子;香蕉"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `name` | string | ✅ | 商品名称，多个用分号分隔 |

---

## cmd=225 — 获取AI使用的摄像头信息

**请求：**
```json
{"cmd": 225}
```

---

## cmd=226 — 添加开机自启

**请求：**
```json
{"cmd": 226}
```

---

## cmd=227 — 局域网数据同步

**请求：**
```json
{
  "cmd": 227,
  "host": "192.168.10.104"
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `host` | string | ✅ | 局域网内目标机器IP |

---

## cmd=228 — 设置图像匹配模式

**请求：**
```json
{
  "cmd": 228,
  "mode": 1
}
```

---

## cmd=229 — 开启/关闭防损模式

**请求：**
```json
{
  "cmd": 229,
  "mode": true
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|:---:|------|
| `mode` | bool | ✅ | true=开启防损，false=关闭 |

---

## cmd=230 — 防损商品确认

**请求：**
```json
{
  "cmd": 230,
  "name": "苹果",
  "code": "1001",
  "plu": "1",
  "priceType": "KGM",
  "requestId": "xxx",
  "confidence": 0.95,
  "operator": "",
  "operatorName": "",
  "originalPrice": 10.0,
  "currentPrice": 200.0,
  "global": false,
  "weight": 1000.0,
  "tare": 10.0,
  "discount": 2.0,
  "imagePath": "C:/Users/.../sf_rec_tmp.jpg",
  "productList": [
    {"name": "苹果", "plu": "1", "confidence": 0.95, "price": 10.0, "priceType": "KGM"},
    {"name": "梨子", "plu": "2", "confidence": 0.03, "price": 20.0, "priceType": "KGM"}
  ]
}
```

---

## cmd=231 — 上传商品列表（防损用）

**请求：**
```json
{
  "cmd": 231,
  "productList": [
    {"name": "苹果", "code": "1001", "plu": "1", "price": 10.0, "current": 10.0, "priceUnit": "KG"},
    {"name": "梨子", "code": "1002", "plu": "2", "price": 20.0, "current": 20.0, "priceUnit": "KG"}
  ]
}
```
