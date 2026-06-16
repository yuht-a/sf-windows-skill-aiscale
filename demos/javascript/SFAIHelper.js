const fs = require('fs');
const os = require('os');
const net = require('net');
const path = require('path');
const http = require('http');
const { exec, spawn } = require('child_process');

/**
 * 食方AI秤内置算法SDK帮助类 — Node.js/Electron
 *
 * 使用方式：
 *   const SFAIHelper = require('./SFAIHelper');
 *   const helper = new SFAIHelper(appAuth, exePath);
 *   helper.setReceiveMessageListener((msg) => { ... });
 *   await helper.initAI();
 */

class SFAIHelper {
  // 消息帧前缀/后缀
  static PREFIX = 'FEEE_';
  static SUFFIX = '_EEEF';
  static LOCALHOST = '127.0.0.1';
  static PORT = 5566;       // 命令端口
  static AUTOPORT = 5533;   // 自动触发端口

  // 所有命令
  static ServerCmd = {
    INITAI: 100,                 // 初始化AI
    WEIGHTCHANGED: 101,          // 重量变化
    SHOWACITVEWND: 102,          // 显示激活窗口
    SHOWOPTIONWND: 103,          // 显示设置窗口
    RECOGNIZE: 200,              // 识别
    CONFIRM: 201,                // 反馈（学习）
    ACTIVE: 202,                 // 激活
    ISACTIVE: 203,               // 检测激活状态
    GETONEPIC: 204,              // 获取当前捕捉图片
    SETAREA: 205,                // 设置标定范围（矩形）
    GETAREA: 206,                // 获取标定范围（矩形）
    REMOVEFEATURE: 207,          // 清除学习特征
    DEACTIVATE: 208,             // 解绑设备
    VERSION: 209,                // 查询版本号
    INITCAMERA: 210,             // 初始化摄像头
    EXPORTFTDB: 211,             // 导出学习文件
    IMPORTFTDB: 212,             // 导入学习文件
    PRODSAMPLE: 213,             // 获取商品示例图片
    SETAREA2: 214,               // 设置标定范围（4点）
    GETAREA2: 215,               // 获取标定范围（4点）
    LEARN: 216,                  // 主动学习
    CLEAN: 217,                  // 特征清理
    CAMERALIST: 218,             // 获取摄像头列表
    QUIT: 219,                   // 退出服务
    UPDATEPRODS: 220,            // 同步商品信息（匹配基础库）
    ALLPRODUCTS: 221,            // 获取所有学习过的商品
    SETPARAM: 222,               // 修改算法参数
    DEVICESTATUS: 223,           // 设备状态
    PRODSAMPLELINKS: 224,        // 批量获取商品图片链接
    GETAIUSEDCARMEAINFO: 225,    // 获取AI使用的摄像头信息
    ADDAUTORUN: 226,             // 添加开机自启
    LANPULLDATA: 227,            // 局域网数据同步
  };

  constructor(appAuth, exePath) {
    this.m_appAuth = appAuth;
    this.m_exePath = exePath;
    this.m_socket = null;
    this.m_autoTriggerSocket = null;
    this.m_requestId = null;
    this.receiveMessageListener = null;
    this.sendMessageListener = null;
    this.socketReceiveStickyWrapMsg = '';
  }

  // ========== 业务接口 ==========

  /** 初始化AI服务 */
  async initAI() {
    const exists = await this.accessFile(this.m_exePath);
    if (!exists) return false;

    const running = await this.serverIsRunning();
    if (running) {
      return await this.tryConnectingSendRequest();
    } else {
      return await this.startExeAndConnect();
    }
  }

  /** 识别商品 */
  recongnize(topK = 5) {
    this.request({ cmd: SFAIHelper.ServerCmd.RECOGNIZE, topK });
  }

  /** 反馈学习（确认） */
  confirm(code, name) {
    if (!this.m_requestId) return;
    this.request({
      cmd: SFAIHelper.ServerCmd.CONFIRM,
      requestId: this.m_requestId,
      data: { code, name }
    });
    this.m_requestId = null;
  }

  /** 匹配基础库 */
  matchBasicModel(products) {
    this.request({
      cmd: SFAIHelper.ServerCmd.UPDATEPRODS,
      reset: false,
      data: products
    });
  }

  /** 显示设置 */
  showSetting() {
    this.request({
      cmd: SFAIHelper.ServerCmd.SHOWOPTIONWND,
      ShowActivateInfo: true,
      ShowCameraInfo: true,
      ShowTriggerInfo: false,
      ShowFuncInfo: false
    });
  }

  /** 导出学习数据 */
  exportLearnData(outputDir) {
    this.request({ cmd: SFAIHelper.ServerCmd.EXPORTFTDB, outputDir });
  }

  /** 导入学习数据 */
  importLearnData(filePath) {
    this.request({ cmd: SFAIHelper.ServerCmd.IMPORTFTDB, file: filePath });
  }

  /** 清除学习数据 */
  cleanLearnData(code) {
    this.request({ cmd: SFAIHelper.ServerCmd.CLEAN, code });
  }

  /** 获取商品图片链接 */
  getAllProductImage(productNames) {
    if (Array.isArray(productNames) && productNames.length > 0) {
      this.request({
        cmd: SFAIHelper.ServerCmd.PRODSAMPLELINKS,
        name: productNames.join(';')
      });
    }
  }

  /** 获取AI使用的摄像头信息 */
  getUsedCameraInfo() {
    this.request({ cmd: SFAIHelper.ServerCmd.GETAIUSEDCARMEAINFO });
  }

  /** 局域网同步学习数据 */
  lanSyncLearnData(host) {
    if (host) this.request({ cmd: SFAIHelper.ServerCmd.LANPULLDATA, host });
  }

  /** 主动学习（图片文件） */
  async learnPicture(code, name, imageFile) {
    const exists = await this.accessFile(imageFile);
    if (code && name && exists) {
      this.request({ cmd: SFAIHelper.ServerCmd.LEARN, code, name, imageFile });
    }
  }

  /** 通知AI重量变化（通过5533端口） */
  async notifyAIWeightChange(weight) {
    if (!this.m_autoTriggerSocket) {
      this.m_autoTriggerSocket = net.createConnection(SFAIHelper.AUTOPORT);
      this.m_autoTriggerSocket.on('connect', () => {
        console.log('AutoTrigger socket connected');
        this.sendRaw({ cmd: SFAIHelper.ServerCmd.WEIGHTCHANGED, weight });
      });
      this.m_autoTriggerSocket.on('error', (err) => {
        console.error('AutoTrigger socket error:', err);
        this.m_autoTriggerSocket = null;
      });
    } else {
      this.sendRaw({ cmd: SFAIHelper.ServerCmd.WEIGHTCHANGED, weight });
    }
  }

  /** 关闭连接 */
  destroy() {
    if (this.m_socket) { this.m_socket.destroy(); this.m_socket = null; }
    if (this.m_autoTriggerSocket) { this.m_autoTriggerSocket.destroy(); this.m_autoTriggerSocket = null; }
  }

  // ========== 通信方法 ==========

  /** 发送命令（5566端口） */
  request(cmdObj) {
    if (!this.m_socket) return false;
    const cmdStr = typeof cmdObj === 'string' ? cmdObj : JSON.stringify(cmdObj);
    const msg = SFAIHelper.PREFIX + cmdStr + SFAIHelper.SUFFIX;
    this.m_socket.write(msg);
    this.sendMessageListener && this.sendMessageListener(cmdStr);
    return true;
  }

  /** 发送原始数据（5533端口，不需要回包） */
  sendRaw(cmdObj) {
    if (!this.m_autoTriggerSocket) return;
    const cmdStr = JSON.stringify(cmdObj);
    const msg = SFAIHelper.PREFIX + cmdStr + SFAIHelper.SUFFIX;
    this.m_autoTriggerSocket.write(msg);
  }

  /** 设置接收消息回调 */
  setReceiveMessageListener(fn) { this.receiveMessageListener = fn; }

  /** 设置发送消息回调 */
  setSendMessageListener(fn) { this.sendMessageListener = fn; }

  // ========== Socket 连接管理 ==========

  /** 创建Socket连接 */
  createSocketServer() {
    return new Promise((resolve) => {
      this.m_socket = net.createConnection(SFAIHelper.PORT);
      this.m_socket.on('connect', () => resolve(true));
      this.m_socket.on('data', async (data) => {
        const msg = await this.parseReceiveMessageListener(data);
        if (msg) this.receiveMessageListener && this.receiveMessageListener(msg);
      });
      this.m_socket.on('close', () => resolve(false));
      this.m_socket.on('error', () => resolve(false));
    });
  }

  /** 尝试连接 */
  async tryConnecting(times) {
    for (let i = 0; i < times; i++) {
      const connected = await this.createSocketServer();
      if (connected) return true;
      await this.sleep(1000);
    }
    return false;
  }

  /** 连接成功后发送初始化请求 */
  async tryConnectingSendRequest() {
    const connected = await this.tryConnecting(10);
    if (connected) {
      this.request({
        cmd: SFAIHelper.ServerCmd.INITAI,
        withPic: false,
        appAuth: this.m_appAuth,
        enableBaseLib: false
      });
      return true;
    }
    // 连接失败 → 杀进程 → 重启 → 重连
    await this.killProcess();
    return await this.startExeAndConnect();
  }

  /** 启动exe并连接 */
  async startExeAndConnect() {
    await this.startExeFile(this.m_exePath);
    await this.sleep(3000);
    const connected = await this.tryConnecting(10);
    if (connected) {
      this.request({
        cmd: SFAIHelper.ServerCmd.INITAI,
        withPic: false,
        appAuth: this.m_appAuth,
        enableBaseLib: false
      });
      return true;
    }
    return false;
  }

  // ========== 消息解析 ==========

  /** 解析Socket收到的消息（处理粘包） */
  async parseReceiveMessageListener(data) {
    if (!data) return null;
    const decodedText = new TextDecoder().decode(data.buffer).trim();
    const regex = /^FEEE_[\s\S]*?_EEEF$/;
    if (regex.test(decodedText)) {
      return await this.parseReceiveMessage(decodedText);
    } else {
      this.socketReceiveStickyWrapMsg += decodedText;
      if (regex.test(this.socketReceiveStickyWrapMsg)) {
        const msg = await this.parseReceiveMessage(this.socketReceiveStickyWrapMsg);
        this.socketReceiveStickyWrapMsg = '';
        return msg;
      }
      return null;
    }
  }

  /** 提取FEEE_和_EEEF之间的JSON */
  async parseReceiveMessage(msg) {
    const regex = /FEEE_([\s\S]*?)_EEEF/;
    const match = msg.match(regex);
    const value = match ? match[1] : null;
    if (value) {
      const obj = JSON.parse(value);
      if (obj.cmd === SFAIHelper.ServerCmd.RECOGNIZE) {
        this.m_requestId = obj.requestId || '';
        // 读取识别图片
        const imgPath = await this.getRecognizeImgBase64();
        obj.imgPath = imgPath;
      }
      return JSON.stringify(obj);
    }
    return null;
  }

  /** 获取识别图片base64 */
  getRecognizeImgBase64() {
    return new Promise((resolve) => {
      const imagePath = path.join(os.tmpdir(), 'sf_rec_tmp.jpg');
      fs.readFile(imagePath, (err, data) => {
        if (err) { resolve(''); return; }
        const base64 = Buffer.from(data).toString('base64');
        resolve(`data:image/jpeg;base64,${base64}`);
      });
    });
  }

  // ========== 进程管理 ==========

  /** 检查进程是否运行 */
  serverIsRunning() {
    return new Promise((resolve) => {
      const cmd = spawn('tasklist', ['/FI', 'IMAGENAME eq SFScalePlugin.exe']);
      let result = '';
      cmd.stdout.on('data', (data) => { result += data.toString(); });
      cmd.on('close', (code) => {
        resolve(code === 0 && result.includes('SFScalePlugin.exe'));
      });
    });
  }

  /** 杀死进程 */
  killProcess() {
    return new Promise((resolve) => {
      const cmd = spawn('taskkill', ['/F', '/IM', 'SFScalePlugin.exe']);
      cmd.on('close', () => resolve(true));
    });
  }

  /** 启动exe */
  startExeFile(exePath) {
    return new Promise((resolve) => {
      exec(exePath, (err) => { resolve(!err); });
    });
  }

  /** 检查文件是否存在 */
  accessFile(filePath) {
    return new Promise((resolve) => {
      fs.access(filePath, (err) => { resolve(!err); });
    });
  }

  /** 休眠 */
  sleep(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms));
  }
}

/**
 * HTTP方式帮助类
 */
class SFAIHttpHelper extends SFAIHelper {
  static HTTP_PORT = '5567';

  constructor(appAuth, exePath) {
    super(appAuth, exePath);
  }

  /** HTTP方式发送命令 */
  async request(cmdObj) {
    const cmdStr = JSON.stringify(cmdObj);
    this.sendMessageListener && this.sendMessageListener(cmdStr);

    try {
      const response = await this.httpPost(cmdObj, '/cmd/');
      const obj = JSON.parse(response);
      if (obj.cmd === SFAIHelper.ServerCmd.RECOGNIZE) {
        this.m_requestId = obj.requestId || '';
      }
      this.receiveMessageListener && this.receiveMessageListener(response);
      return true;
    } catch {
      return false;
    }
  }

  /** HTTP POST请求 */
  httpPost(data, serviceUrl) {
    return new Promise((resolve, reject) => {
      const postData = JSON.stringify(data);
      const options = {
        protocol: 'http:',
        host: SFAIHelper.LOCALHOST,
        port: SFAIHttpHelper.HTTP_PORT,
        path: serviceUrl,
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': Buffer.byteLength(postData)
        }
      };
      const req = http.request(options, (res) => {
        let body = '';
        res.on('data', (chunk) => { body += chunk; });
        res.on('end', () => resolve(body));
      });
      req.on('error', reject);
      req.write(postData);
      req.end();
    });
  }

  /** HTTP方式不支持重量触发 */
  notifyAIWeightChange() { /* 不支持 */ }
}

module.exports = { SFAIHelper, SFAIHttpHelper };

// ========== 使用示例 ==========
/*
const { SFAIHelper, SFAIHttpHelper } = require('./SFAIHelper');

const appAuth = 'SEx6Z3NhWGhaQ0hYS2toWjFmcTZvRTd2SjgyTWZYUUU6VVZTdmJoenNNVndLdmdMZzhJaEZPemNLWmpOUkZBNGI=';
const exePath = 'C:/path/to/SFScalePlugin.exe';

// Socket方式
const helper = new SFAIHelper(appAuth, exePath);
// HTTP方式
// const helper = new SFAIHttpHelper(appAuth, exePath);

helper.setReceiveMessageListener((msg) => {
  const obj = JSON.parse(msg);
  if (obj.cmd === 200) {
    // 识别结果
    console.log('识别结果:', obj.data);
    console.log('requestId:', obj.requestId);
    // 用户选择后 → helper.confirm(code, name);
  }
});

await helper.initAI();

// 匹配基础库
helper.matchBasicModel([
  { code: '1001', name: '苹果' },
  { code: '1002', name: '梨子' },
]);

// 识别
helper.recongnize(5);

// 确认
helper.confirm('1001', '苹果');

// 重量变化通知
helper.notifyAIWeightChange(1.234);
*/
