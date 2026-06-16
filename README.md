# 食方AI秤内置算法 SDK

[![C#](https://img.shields.io/badge/C%23-SDK-brightgreen)](demos/csharp/SFAIHelper.cs)
[![JavaScript](https://img.shields.io/badge/JavaScript-SDK-yellow)](demos/javascript/SFAIHelper.js)
[![Delphi](https://img.shields.io/badge/Delphi-SDK-blue)](demos/delphi/SFAIHelper.pas)

食方AI秤内置算法 SDK —— 帮助收银软件快速接入AI商品识别。

## 快速开始

```csharp
var helper = new SFAIHelper(appAuth, @"C:\path\to\SFScalePlugin.exe");

// 初始化AI
helper.initAI();

// 匹配基础库（首次部署）
helper.matchBasicModel(products);

// 识别
helper.recongnize(5);

// 监听识别结果
helper.OnReceivedData += (obj) => {
    if (obj["cmd"] == 200) {
        // 展示Top5结果
        // 用户选择后 → helper.confirm(code, name)
    }
};

// 电子秤重量变化 → 自动触发识别
helper.notifyAIWeightChange(weight);
```

## 文档

| 文档 | 链接 |
|------|------|
| 主文档 | [SKILL.md](SKILL.md) |
| 原理篇 | [guides/getting-started.md](guides/getting-started.md) |
| 注意点 | [guides/important-notes.md](guides/important-notes.md) |
| 电子秤对接 | [guides/scale-integration.md](guides/scale-integration.md) |
| API参考 | [references/api-reference.md](references/api-reference.md) |
| 检查清单 | [guides/checklist.md](guides/checklist.md) |
| FAQ | [references/faq.md](references/faq.md) |

## Demo 代码

| 语言 | 文件 |
|------|------|
| C# (Socket/HTTP) | [demos/csharp/SFAIHelper.cs](demos/csharp/SFAIHelper.cs) |
| JavaScript (Socket/HTTP) | [demos/javascript/SFAIHelper.js](demos/javascript/SFAIHelper.js) |
| Delphi (Socket/HTTP) | [demos/delphi/SFAIHelper.pas](demos/delphi/SFAIHelper.pas) |

## 端口

| 服务 | 端口 | 协议 |
|------|------|------|
| 命令端口 | 5566 | TCP Socket (推荐) |
| HTTP端口 | 5567 | HTTP POST |
| 自动触发端口 | 5533 | TCP Socket (广播) |
