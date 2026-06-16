# 对接检查清单

## 环境准备
- [ ] 收银机已安装食方AI秤专用摄像头及驱动
- [ ] SFScalePlugin.exe 及相关DLL已部署到收银机
- [ ] 已获取 appAuth 授权码（联系食方分配）
- [ ] 电子秤已通过串口连接到收银机

## 初始化
- [ ] `SFAIHelper` 类已集成到收银软件项目中
- [ ] 传入正确的 `appAuth` 参数
- [ ] 传入正确的 `SFScalePlugin.exe` 路径
- [ ] `initAI()` 返回 true（连接成功）
- [ ] initAI 成功后能收到 VERSION 和 ISACTIVE 的响应

## 识别流程
- [ ] `recongnize(5)` 能正常发送识别请求
- [ ] 收到 cmd=200 响应，包含 `data[]` 识别结果
- [ ] 正确记录 `requestId`
- [ ] 能读取 `%TEMP%/sf_rec_tmp.jpg` 显示识别图片
- [ ] 识别结果按 `confidence` 降序排列，展示Top5

## 反馈学习
- [ ] 用户选择商品后调用 `confirm(code, name)`
- [ ] confirm 请求中携带了正确的 `requestId`
- [ ] confirm 成功后 AI 学习生效（再次识别更准确）

## 电子秤对接
- [ ] 串口参数配置正确（端口、波特率）
- [ ] 能正确解析 OS2 协议的重量数据
- [ ] 重量变化时调用 `notifyAIWeightChange(weight)`
- [ ] 5533端口 Socket 已连接（用于自动触发识别）
- [ ] 重量稳定判断逻辑已实现
- [ ] 重量异常（<-10）时有错误提示

## 基础库匹配
- [ ] 首次部署时调用了 `matchBasicModel(products)`
- [ ] 传入了完整的商品列表（code + name）
- [ ] 匹配后基础商品无需学习即可识别

## 学习数据管理
- [ ] 导出学习数据功能正常（`exportLearnData`）
- [ ] 导入学习数据功能正常（`importLearnData`）
- [ ] 清除学习数据功能正常（`cleanLearnData`）
- [ ] 局域网同步功能正常（`LanSyncLearnData`）

## 消息帧处理
- [ ] TCP Socket 消息使用 `FEEE_`/`_EEEF` 帧格式
- [ ] 实现了粘包/拆包处理
- [ ] WEIGHTCHANGED（cmd=101）发送后不需要等待回包
- [ ] 其他命令发送后能正确接收响应

## 进程管理
- [ ] initAI 时检查 SFScalePlugin.exe 是否运行
- [ ] 未运行时自动启动 SFScalePlugin.exe
- [ ] 连接失败时能杀死进程并重新启动
- [ ] 最多重试10次连接

## 断线重连
- [ ] Socket 断开时能自动检测
- [ ] 实现了重连机制
- [ ] 重连成功后重新调用 initAI
- [ ] 重连期间不阻塞收银主流程

## 端到端测试
- [ ] 放商品到秤上 → 重量显示正确
- [ ] 重量稳定后 → AI自动识别
- [ ] 识别结果Top5中包含正确商品
- [ ] 选择正确商品 → confirm → 学习生效
- [ ] 再次放同一商品 → 识别更准确
- [ ] 匹配基础库后 → 基础商品可直接识别
- [ ] 断开连接 → 自动重连 → 继续正常使用

## 程序退出
- [ ] 收银软件退出时关闭所有 Socket 连接
- [ ] 停止电子秤串口读取
- [ ] 不会导致未处理的异常或崩溃
