---
name: "sf-ai-scale-sdk-integration"
description: "食方AI秤内置算法SDK对接技能。当收银软件开发者需要接入食方AI秤识别服务、了解TCP Socket/HTTP API接口、实现商品识别与反馈学习、电子秤重量触发识别、学习数据导入导出、局域网同步、基础库匹配、防损功能时调用此技能。覆盖C#、JavaScript(Node.js/Electron)和Delphi三种对接方式的完整Demo。"
---

# 食方AI秤内置算法 SDK 对接指南

> **快速导航：** [原理篇](guides/getting-started.md) | [注意点](guides/important-notes.md) | [电子秤对接](guides/scale-integration.md) | [API参考](references/api-reference.md) | [C# Demo](demos/csharp/SFAIHelper.cs) | [JS Demo](demos/javascript/SFAIHelper.js) | [Delphi Demo](demos/delphi/SFAIHelper.pas) | [检查清单](guides/checklist.md) | [FAQ](references/faq.md)

## 概述

食方AI秤内置算法SDK通过AI摄像头自动识别商品（水果、蔬菜、散装零食等），将识别结果返回给收银软件。收银软件通过 **TCP Socket（推荐）** 或 HTTP 与AI秤服务（SFScalePlugin.exe）通信。

## 快速开始（3分钟）

```
1. 创建 SFAIHelper(appAuth, exePath)
2. initAI() → 自动启动SFScalePlugin.exe并连接 127.0.0.1:5566
3. recongnize(5) → 识别当前摄像头画面，返回Top5结果
4. confirm(code, name) → 确认识别结果，反馈学习
5. 电子秤重量变化时 notifyAIWeightChange(weight) → 触发自动识别
```

## 两种通信方式

| | TCP Socket（推荐） | HTTP |
|---|---|---|
| **地址** | `127.0.0.1:5566` | `http://127.0.0.1:5567/cmd/` |
| **自动触发端口** | `127.0.0.1:5533` | 不支持 |
| **消息帧格式** | `FEEE_{JSON}_EEEF` | POST JSON |
| **接收识别结果** | ✅ 主动推送 | ✅ 请求-响应 |
| **重量触发识别** | ✅ 5533端口监听 | ❌ 不支持 |
| **适用场景** | 正式使用（含自动触发） | 简单对接 |

## 命令一览

| cmd | 名称 | 功能 | 方向 |
|-----|------|------|------|
| 100 | INITAI | 初始化AI服务 | → 服务 |
| 101 | WEIGHTCHANGED | 通知重量变化 | → 服务 |
| 102 | SHOWACITVEWND | 显示激活窗口 | → 服务 |
| 103 | SHOWOPTIONWND | 显示设置窗口 | → 服务 |
| 200 | RECOGNIZE | 识别商品 | → 服务 |
| 201 | CONFIRM | 反馈学习（确认） | → 服务 |
| 202 | ACTIVE | 激活设备 | → 服务 |
| 203 | ISACTIVE | 检测激活状态 | → 服务 |
| 204 | GETONEPIC | 获取当前摄像头图片 | → 服务 |
| 205 | SETAREA | 设置标定范围（矩形） | → 服务 |
| 206 | GETAREA | 获取标定范围（矩形） | → 服务 |
| 207 | REMOVEFEATURE | 清除学习特征 | → 服务 |
| 208 | DEACTIVATE | 解绑设备 | → 服务 |
| 209 | VERSION | 查询版本号 | → 服务 |
| 210 | INITCAMERA | 初始化摄像头 | → 服务 |
| 211 | EXPORTFTDB | 导出学习文件 | → 服务 |
| 212 | IMPORTFTDB | 导入学习文件 | → 服务 |
| 213 | PRODSAMPLE | 获取商品示例图片 | → 服务 |
| 214 | SETAREA2 | 设置标定范围（4点） | → 服务 |
| 215 | GETAREA2 | 获取标定范围（4点） | → 服务 |
| 216 | LEARN | 主动学习（图片文件） | → 服务 |
| 217 | CLEAN | 特征清理 | → 服务 |
| 218 | CAMERALIST | 获取摄像头列表 | → 服务 |
| 219 | QUIT | 退出服务 | → 服务 |
| 220 | UPDATEPRODS | 同步商品信息（匹配基础库） | → 服务 |
| 221 | ALLPRODUCTS | 获取所有学习过的商品 | → 服务 |
| 222 | SETPARAM | 修改算法参数 | → 服务 |
| 223 | DEVICESTATUS | 设备状态 | → 服务 |
| 224 | PRODSAMPLELINKS | 批量获取商品图片链接 | → 服务 |
| 225 | GETAIUSEDCARMEAINFO | 获取AI使用的摄像头信息 | → 服务 |
| 226 | ADDAUTORUN | 添加开机自启 | → 服务 |
| 227 | LANPULLDATA | 局域网数据同步 | → 服务 |
| 228 | SETIMGAEMATCHMODE | 设置图像匹配模式 | → 服务 |
| 229 | OPENLOSSPREVENT | 开启防损模式 | → 服务 |
| 230 | LOSSPREVENTPRODUCT | 防损商品确认 | → 服务 |
| 231 | UPLOADPRODUT | 上传商品列表 | → 服务 |

## 对接检查清单（核心）

- [ ] `initAI()` 成功连接（SFScalePlugin.exe已启动 + Socket连接成功）
- [ ] `initAI()` 中传入了正确的 `appAuth`（联系食方分配）
- [ ] 识别结果中正确获取 `requestId`，用于后续 `confirm()`
- [ ] `confirm()` 在用户选择商品后调用，实现反馈学习
- [ ] 电子秤重量变化时调用 `notifyAIWeightChange(weight)`
- [ ] 实现了断线重连机制（插件可能重启）
- [ ] 重连成功后重新调用 `initAI()`

## 详细文档

| 文档 | 内容 |
|------|------|
| [原理篇](guides/getting-started.md) | 架构图、通信协议、完整流程图 |
| [注意点](guides/important-notes.md) | 消息帧格式、粘包处理、appAuth、重连策略 |
| [电子秤对接](guides/scale-integration.md) | 串口读取、OS2协议、重量触发识别 |
| [API参考](references/api-reference.md) | 全部28+个cmd的请求/响应格式 |
| [检查清单](guides/checklist.md) | 30+项逐条检查 |
| [FAQ](references/faq.md) | 常见问题及解答 |

## Demo 代码

| 语言 | 文件 | 特点 |
|------|------|------|
| C# | [SFAIHelper.cs](demos/csharp/SFAIHelper.cs) | 完整类、Socket/HTTP双模式、自动重连 |
| JavaScript | [SFAIHelper.js](demos/javascript/SFAIHelper.js) | 完整类、Node.js/Electron、Socket/HTTP双模式 |
| Delphi | [SFAIHelper.pas](demos/delphi/SFAIHelper.pas) | 完整类、Socket/HTTP双模式、进程管理 |
