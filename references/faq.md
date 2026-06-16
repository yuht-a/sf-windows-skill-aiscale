# 常见问题

### Q: initAI() 一直返回 false 怎么办？

检查以下几点：
1. `appAuth` 是否正确（联系食方确认）
2. `SFScalePlugin.exe` 路径是否正确
3. SFScalePlugin.exe 所需的DLL是否都在同目录下
4. 尝试手动启动 SFScalePlugin.exe 看是否报错
5. 检查防火墙是否阻止了5566/5567端口

### Q: 识别结果怎么没有推送到收银软件？

1. 确保使用 TCP Socket 方式连接到5566端口
2. 如果是自动触发模式，确保5533端口也已连接
3. 检查消息帧格式是否正确（`FEEE_`/`_EEEF`）
4. 检查粘包处理逻辑是否正确

### Q: confirm 后识别准确率没有提升？

1. 确认 confirm 时携带了正确的 `requestId`
2. 确认 `requestId` 不是空的（在收到 cmd=200 响应时记录）
3. 同一商品需要多次 confirm 才能显著提升准确率
4. 检查 confirm 的 code 和 name 是否与 matchBasicModel 中的一致

### Q: 识别图片在哪里获取？

识别成功后，AI服务将当前摄像头画面保存到系统临时目录：
- Windows: `%TEMP%\sf_rec_tmp.jpg`
- C# 获取路径: `Path.Combine(Path.GetTempPath(), "sf_rec_tmp.jpg")`
- Node.js 获取路径: `path.join(os.tmpdir(), 'sf_rec_tmp.jpg')`

每次识别都会覆盖此文件，收到识别结果后应立即读取。

### Q: 电子秤重量读取不到？

1. 检查串口号是否正确（设备管理器中查看）
2. 检查波特率是否匹配（常见9600）
3. 确认电子秤协议是OS2（顶尖秤），其他协议需要另行适配
4. 检查串口是否被其他程序占用

### Q: 重量触发识别不生效？

1. 确保5533端口的Socket已连接
2. 确保 `notifyAIWeightChange(weight)` 被持续调用
3. 重量需要达到触发阈值且稳定后才会识别
4. 检查5533端口连接是否断开

### Q: 基础库匹配后还是识别不出来？

1. 确认 `matchBasicModel` 传入的商品名称与基础库中的名称一致
2. 基础库只覆盖常见商品，特殊品种需要手动学习
3. 首次匹配后建议再进行几次 confirm 反馈学习
4. 可以用 `enableBaseLib: true` 在初始化时开启基础库

### Q: 局域网同步学习数据怎么用？

1. 确保两台机器在同一局域网
2. 目标机器上已有学习数据
3. 调用 `LanSyncLearnData("目标机器IP")`
4. 同步完成后本机即可识别目标机器学习过的商品

### Q: Socket连接经常断开怎么办？

1. 实现断线重连机制
2. 重连后重新调用 `initAI()`
3. 检查SFScalePlugin.exe是否崩溃重启
4. 检查是否有其他程序连接了5566端口（只支持一个客户端）

### Q: 如何选择 Socket 还是 HTTP 方式？

| 场景 | 推荐方式 |
|------|----------|
| 正式生产环境 | TCP Socket（支持自动触发） |
| 简单对接/测试 | HTTP |
| 需要重量触发识别 | TCP Socket（必须） |
| 不需要自动触发 | 两者均可 |

### Q: SFScalePlugin.exe 需要哪些DLL？

SFScalePlugin.exe 运行需要以下DLL（在同目录下）：
- SFScaleSDK.dll — 核心SDK
- SFNN.dll — 神经网络推理
- MiniDNNLib.dll — 深度学习库
- Qt5Core.dll, Qt5Gui.dll, Qt5Widgets.dll 等 — Qt框架
- openvino.dll — OpenVINO推理引擎
- opencv_*.dll — OpenCV图像处理
- model/ 目录下的模型文件

### Q: 如何获取 appAuth？

联系食方技术支持获取。appAuth 与设备绑定，每台设备需要单独申请。

### Q: 支持哪些编程语言？

SDK本身是通信协议，理论上任何支持TCP Socket或HTTP的语言都可以对接。官方提供了：
- C# Demo（WinForms）
- C++ Demo（Qt）
- Delphi Demo
- JavaScript Demo（Node.js/Electron）
