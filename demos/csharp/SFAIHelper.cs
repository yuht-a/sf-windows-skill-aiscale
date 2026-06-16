using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Net.Sockets;
using System.Net;
using System.IO;
using System.Diagnostics;
using Newtonsoft.Json.Linq;
using Newtonsoft.Json;

/*
   食方AI秤内置算法SDK帮助类 — Windows平台
   该文件可以直接加入调用方代码中使用

   第一步: 创建一个SFAIHelper对象
   第二步: 初始化AI — initAI()
   第三步: 识别 + 确认 — recongnize() / confirm()
   其他: 电子秤重量通知、学习数据管理、基础库匹配等
*/

namespace SFAI
{
    // ========== 常量定义 ==========
    class GlobalConst
    {
        public static string PREFIX     = "FEEE_";
        public static string SUFFIX     = "_EEEF";
        public static string LOCALHOST  = "127.0.0.1";
        public static int    PORT       = 5566;   // 命令端口
        public static int    AUTOPORT   = 5533;   // 自动触发端口
    }

    // ========== 命令枚举 ==========
    enum ServerCmd
    {
        INITAI               = 100,   // 初始化AI
        WEIGHTCHANGED        = 101,   // 重量变化
        SHOWACITVEWND        = 102,   // 显示激活窗口
        SHOWOPTIONWND        = 103,   // 显示设置窗口
        RECOGNIZE            = 200,   // 识别
        CONFIRM              = 201,   // 反馈（学习）
        ACTIVE               = 202,   // 激活
        ISACTIVE             = 203,   // 检测激活状态
        GETONEPIC            = 204,   // 获取当前捕捉图片
        SETAREA              = 205,   // 设置标定范围（矩形）
        GETAREA              = 206,   // 获取标定范围（矩形）
        REMOVEFEATURE        = 207,   // 清除学习特征
        DEACTIVATE           = 208,   // 解绑设备
        VERSION              = 209,   // 查询版本号
        INITCAMERA           = 210,   // 初始化摄像头
        EXPORTFTDB           = 211,   // 导出学习文件
        IMPORTFTDB           = 212,   // 导入学习文件
        PRODSAMPLE           = 213,   // 获取商品示例图片
        SETAREA2             = 214,   // 设置标定范围（4点）
        GETAREA2             = 215,   // 获取标定范围（4点）
        LEARN                = 216,   // 主动学习
        CLEAN                = 217,   // 特征清理
        CAMERALIST           = 218,   // 获取摄像头列表
        QUIT                 = 219,   // 退出服务
        UPDATEPRODS          = 220,   // 同步商品信息（匹配基础库）
        ALLPRODUCTS          = 221,   // 获取所有学习过的商品
        SETPARAM             = 222,   // 修改算法参数
        DEVICESTATUS         = 223,   // 设备状态
        PRODSAMPLELINKS      = 224,   // 批量获取商品图片链接
        GETAIUSEDCARMEAINFO  = 225,   // 获取AI使用的摄像头信息
        ADDAUTORUN           = 226,   // 添加开机自启
        LANPULLDATA          = 227,   // 局域网数据同步
    }

    // ========== TCP Socket 方式 ==========
    public class SFAIHelper
    {
        // ===== 事件 =====
        /// <summary>收到服务端响应</summary>
        public delegate void ReceivedDataDelegate(JObject data);
        public event ReceivedDataDelegate OnReceivedData;

        /// <summary>已发送命令</summary>
        public delegate void SendedDataDelegate(JObject data);
        public event SendedDataDelegate OnSendedData;

        // ===== 字段 =====
        protected Socket m_socket = null;
        protected Socket m_autoTriggerSocket = null;
        protected string m_appAuth;
        protected string m_exePath;
        protected string m_requestId = "";
        protected bool m_bStop = false;
        protected Thread m_receiveThread = null;

        // ===== 构造 =====
        public SFAIHelper(string appAuth, string exePath)
        {
            m_appAuth = appAuth;
            m_exePath = exePath;
            m_receiveThread = new Thread(ReceiveLoop);
            m_receiveThread.IsBackground = true;
            m_receiveThread.Start();
        }

        // ===== 业务接口 =====

        /// <summary>初始化AI服务（必须首先调用）</summary>
        public virtual bool initAI()
        {
            if (!File.Exists(m_exePath)) return false;

            if (!ServerIsRunning())
            {
                Process.Start(m_exePath);
                Thread.Sleep(3000);
            }

            if (!TryConnecting(10))
            {
                KillProcess();
                Process.Start(m_exePath);
                Thread.Sleep(3000);
                if (!TryConnecting(10)) return false;
            }

            // 查询版本
            SendCommand(CreateCmd(ServerCmd.VERSION));
            // 检测激活状态
            SendCommand(CreateCmd(ServerCmd.ISACTIVE));
            // 初始化AI
            JObject initObj = new JObject();
            initObj["cmd"] = (int)ServerCmd.INITAI;
            initObj["withPic"] = false;
            initObj["appAuth"] = m_appAuth;
            initObj["enableBaseLib"] = false;
            initObj["systemTrayVisible"] = true;
            SendCommand(initObj);

            return true;
        }

        /// <summary>识别商品（TopK）</summary>
        public bool recongnize(int topk = 5)
        {
            JObject obj = CreateCmd(ServerCmd.RECOGNIZE);
            obj["topK"] = topk;
            return SendCommand(obj);
        }

        /// <summary>反馈学习（确认），用户选择正确商品后调用</summary>
        public bool confirm(string code, string name)
        {
            if (string.IsNullOrEmpty(m_requestId)) return false;

            JObject obj = CreateCmd(ServerCmd.CONFIRM);
            obj["requestId"] = m_requestId;

            JObject data = new JObject();
            data["code"] = code;
            data["name"] = name;
            obj["data"] = data;

            m_requestId = "";
            return SendCommand(obj);
        }

        /// <summary>匹配基础库（首次部署时调用一次）</summary>
        public bool matchBasicModel(Dictionary<string, string> products)
        {
            JObject obj = CreateCmd(ServerCmd.UPDATEPRODS);
            obj["reset"] = false;

            JArray arr = new JArray();
            foreach (var p in products)
            {
                JObject item = new JObject();
                item["code"] = p.Key;
                item["name"] = p.Value;
                arr.Add(item);
            }
            obj["data"] = arr;
            return SendCommand(obj);
        }

        /// <summary>显示设置窗口</summary>
        public bool showSetting()
        {
            JObject obj = CreateCmd(ServerCmd.SHOWOPTIONWND);
            obj["ShowActivateInfo"] = true;
            obj["ShowCameraInfo"] = true;
            obj["ShowTriggerInfo"] = false;
            obj["ShowFuncInfo"] = false;
            return SendCommand(obj);
        }

        /// <summary>导出学习数据</summary>
        public bool exportLearnData(string outputDir)
        {
            JObject obj = CreateCmd(ServerCmd.EXPORTFTDB);
            obj["outputDir"] = outputDir;
            return SendCommand(obj);
        }

        /// <summary>导入学习数据</summary>
        public bool importLearnData(string filePath)
        {
            if (!File.Exists(filePath)) return false;
            JObject obj = CreateCmd(ServerCmd.IMPORTFTDB);
            obj["file"] = filePath;
            return SendCommand(obj);
        }

        /// <summary>清除学习数据</summary>
        public bool cleanLearnData(string code = "")
        {
            JObject obj = CreateCmd(ServerCmd.CLEAN);
            if (!string.IsNullOrEmpty(code)) obj["code"] = code;
            return SendCommand(obj);
        }

        /// <summary>获取商品图片链接</summary>
        public bool getAllProductImage(List<string> productNames)
        {
            if (productNames == null || productNames.Count == 0) return false;
            JObject obj = CreateCmd(ServerCmd.PRODSAMPLELINKS);
            obj["name"] = string.Join(";", productNames);
            return SendCommand(obj);
        }

        /// <summary>获取AI使用的摄像头信息</summary>
        public bool getUsedCameraInfo()
        {
            return SendCommand(CreateCmd(ServerCmd.GETAIUSEDCARMEAINFO));
        }

        /// <summary>局域网同步学习数据</summary>
        public bool LanSyncLearnData(string host)
        {
            if (string.IsNullOrEmpty(host)) return false;
            JObject obj = CreateCmd(ServerCmd.LANPULLDATA);
            obj["host"] = host;
            return SendCommand(obj);
        }

        /// <summary>主动学习（图片文件）</summary>
        public bool LearnPicture(string code, string name, string imageFile)
        {
            if (string.IsNullOrEmpty(code) || string.IsNullOrEmpty(imageFile) || !File.Exists(imageFile))
                return false;
            JObject obj = CreateCmd(ServerCmd.LEARN);
            obj["code"] = code;
            obj["name"] = name;
            obj["imageFile"] = imageFile;
            return SendCommand(obj);
        }

        /// <summary>通知AI重量变化（持续调用，通过5533端口）</summary>
        public void notifyAIWeightChange(double weight)
        {
            if (m_autoTriggerSocket == null)
            {
                m_autoTriggerSocket = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.IP);
                try
                {
                    m_autoTriggerSocket.Connect(GlobalConst.LOCALHOST, GlobalConst.AUTOPORT);
                }
                catch
                {
                    m_autoTriggerSocket = null;
                    return;
                }
            }

            JObject obj = CreateCmd(ServerCmd.WEIGHTCHANGED);
            obj["weight"] = weight;
            SendRaw(obj); // 重量通知不需要等待回包
        }

        /// <summary>停止接收</summary>
        public void Stop()
        {
            m_bStop = true;
            m_socket?.Close();
            m_autoTriggerSocket?.Close();
        }

        // ===== 内部实现 =====

        protected virtual bool SendCommand(JObject cmd)
        {
            if (m_socket == null || !m_socket.Connected) return false;

            try
            {
                byte[] data = Encoding.UTF8.GetBytes(
                    GlobalConst.PREFIX + cmd.ToString(Formatting.None) + GlobalConst.SUFFIX);
                m_socket.Send(data);
                OnSendedData?.Invoke(cmd);
            }
            catch { return false; }
            return true;
        }

        private void SendRaw(JObject cmd)
        {
            if (m_autoTriggerSocket == null || !m_autoTriggerSocket.Connected) return;
            try
            {
                byte[] data = Encoding.UTF8.GetBytes(
                    GlobalConst.PREFIX + cmd.ToString(Formatting.None) + GlobalConst.SUFFIX);
                m_autoTriggerSocket.Send(data);
            }
            catch { }
        }

        private JObject CreateCmd(ServerCmd cmd)
        {
            JObject obj = new JObject();
            obj["cmd"] = (int)cmd;
            return obj;
        }

        /// <summary>接收线程 — 处理粘包/拆包</summary>
        private void ReceiveLoop()
        {
            while (!m_bStop)
            {
                try
                {
                    if (m_socket != null && m_socket.Connected)
                    {
                        List<byte> buffer = new List<byte>();
                        byte[] recvBuf = new byte[2048];
                        int len = 0;
                        while ((len = m_socket.Receive(recvBuf)) > 0)
                        {
                            buffer.AddRange(recvBuf.Take(len));
                            buffer = ProcessBuffer(buffer);
                        }
                    }
                }
                catch { }
            }
        }

        /// <summary>处理粘包 — 提取完整帧</summary>
        private List<byte> ProcessBuffer(List<byte> buffer)
        {
            if (buffer.Count == 0) return buffer;

            // 查找 FEEE_ 开头
            int start = IndexOf(buffer, Encoding.UTF8.GetBytes(GlobalConst.PREFIX));
            if (start < 0) return new List<byte>();

            // 查找 _EEEF 结尾
            int end = IndexOf(buffer, Encoding.UTF8.GetBytes(GlobalConst.SUFFIX), start + 5);
            if (end < 0) return buffer; // 没有完整帧尾，等待更多数据

            // 提取JSON
            int jsonStart = start + 5;
            int jsonLen = end - jsonStart;
            string json = Encoding.UTF8.GetString(buffer.Skip(jsonStart).Take(jsonLen).ToArray());

            // 处理消息
            try
            {
                JObject obj = JObject.Parse(json);
                int cmd = obj.GetValue("cmd").ToObject<int>();
                if (cmd == (int)ServerCmd.RECOGNIZE)
                    m_requestId = obj.GetValue("requestId")?.ToString() ?? "";
                OnReceivedData?.Invoke(obj);
            }
            catch { }

            // 移除已处理的数据
            List<byte> remaining = buffer.Skip(end + 5).ToList();
            return ProcessBuffer(remaining); // 递归处理剩余数据
        }

        private int IndexOf(List<byte> buffer, byte[] pattern, int startIndex = 0)
        {
            for (int i = startIndex; i <= buffer.Count - pattern.Length; i++)
            {
                bool found = true;
                for (int j = 0; j < pattern.Length; j++)
                {
                    if (buffer[i + j] != pattern[j]) { found = false; break; }
                }
                if (found) return i;
            }
            return -1;
        }

        protected bool TryConnecting(int times)
        {
            if (m_socket == null)
                m_socket = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.IP);

            for (int i = 0; i < times; i++)
            {
                if (!m_socket.Connected)
                {
                    try { m_socket.Connect(GlobalConst.LOCALHOST, GlobalConst.PORT); }
                    catch { continue; }
                }
                return true;
            }
            return m_socket.Connected;
        }

        protected bool ServerIsRunning()
        {
            return Process.GetProcessesByName("SFScalePlugin").Length > 0;
        }

        protected void KillProcess()
        {
            foreach (var p in Process.GetProcessesByName("SFScalePlugin"))
                p.Kill();
        }
    }

    // ========== HTTP 方式 ==========
    public class SFAIHttpHelper : SFAIHelper
    {
        public SFAIHttpHelper(string appAuth, string exePath) : base(appAuth, exePath) { }

        public override bool initAI()
        {
            if (!File.Exists(m_exePath)) return false;

            if (!ServerIsRunning())
            {
                Process.Start(m_exePath);
                Thread.Sleep(3000);
            }

            for (int i = 0; i < 10; i++)
            {
                try
                {
                    JObject obj = new JObject();
                    obj["cmd"] = (int)ServerCmd.INITAI;
                    obj["withPic"] = false;
                    obj["appAuth"] = m_appAuth;
                    obj["enableBaseLib"] = false;
                    if (SendCommand(obj)) return true;
                }
                catch { continue; }
            }
            return false;
        }

        protected override bool SendCommand(JObject cmd)
        {
            try
            {
                string url = "http://127.0.0.1:5567/cmd/";
                string json = JsonConvert.SerializeObject(cmd);
                byte[] data = Encoding.UTF8.GetBytes(json);

                OnSendedData?.Invoke(cmd);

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
                reader.Close();
                response.Close();

                JObject obj = JObject.Parse(result);
                if (obj != null)
                {
                    int c = obj.GetValue("cmd").ToObject<int>();
                    if (c == (int)ServerCmd.RECOGNIZE)
                        m_requestId = obj.GetValue("requestId")?.ToString() ?? "";
                    OnReceivedData?.Invoke(obj);
                    return true;
                }
            }
            catch { }
            return false;
        }
    }

    // ========== 使用示例 ==========
    public class UsageExample
    {
        private SFAIHelper m_helper;

        public void Init()
        {
            string appAuth = "SEx6Z3NhWGhaQ0hYS2toWjFmcTZvRTd2SjgyTWZYUUU6VVZTdmJoenNNVndLdmdMZzhJaEZPemNLWmpOUkZBNGI=";
            string exePath = @"C:\path\to\SFScalePlugin.exe";

            // 选择 Socket 或 HTTP 方式
            m_helper = new SFAIHelper(appAuth, exePath);
            // m_helper = new SFAIHttpHelper(appAuth, exePath);

            // 监听响应
            m_helper.OnReceivedData += (obj) =>
            {
                int cmd = obj.GetValue("cmd").ToObject<int>();
                if (cmd == (int)ServerCmd.RECOGNIZE)
                {
                    // 识别结果
                    JArray results = obj.GetValue("data").ToObject<JArray>();
                    string requestId = obj.GetValue("requestId").ToString();

                    // 显示识别图片
                    string imgPath = Path.Combine(Path.GetTempPath(), "sf_rec_tmp.jpg");

                    // TODO: 展示Top5结果供收银员选择
                }
                else if (cmd == (int)ServerCmd.INITAI)
                {
                    int status = obj.GetValue("status").ToObject<int>();
                    // status==0 初始化成功
                }
            };

            // 初始化
            if (!m_helper.initAI())
            {
                // 初始化失败
                return;
            }

            // 首次部署：匹配基础库
            var products = new Dictionary<string, string>
            {
                {"1001", "苹果"}, {"1002", "梨子"}, {"1003", "香蕉"}
            };
            m_helper.matchBasicModel(products);
        }

        public void OnRecognize() => m_helper?.recongnize(5);

        public void OnConfirm(string code, string name) => m_helper?.confirm(code, name);

        public void OnWeightChanged(double weight) => m_helper?.notifyAIWeightChange(weight);
    }
}
