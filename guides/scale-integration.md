# 第三篇：电子秤对接

## 3.1 概述

食方AI秤的核心场景是：电子秤称重 → AI识别商品 → 收银结算。收银软件需要从电子秤的串口读取重量数据，并在重量稳定时通知AI服务进行识别。

## 3.2 串口配置

| 参数 | 典型值 | 说明 |
|------|--------|------|
| 端口 | COM1, COM2, ... | 根据实际连接 |
| 波特率 | 9600 | 最常用，部分秤为 1200/4800/115200 |
| 数据位 | 8 | |
| 奇偶校验 | None | |
| 停止位 | 1 | |

```csharp
// C# 串口初始化
SerialPort port = new SerialPort();
port.PortName = "COM3";
port.BaudRate = 9600;
port.DataBits = 8;
port.Parity = Parity.None;
port.StopBits = StopBits.One;
port.Open();
```

## 3.3 OS2协议（顶尖秤）

顶尖电子秤使用OS2协议，每包16字节：

```
字节结构：
[SOH][STX][STA][Sign][Weight(6字节)][WeightUnit(2字节)][BCC][ETX][EOT][STA2]
 0x01  0x02  0x53  +/-   "001.23"     "kg"/"g"          校验  0x03  0x04  状态
```

| 字段 | 偏移 | 长度 | 说明 |
|------|------|------|------|
| SOH | 0 | 1 | 固定 0x01 |
| STX | 1 | 1 | 固定 0x02 |
| STA | 2 | 1 | 状态字节 0x53 |
| Sign | 3 | 1 | 符号：0x2D=负, 0x20=正 |
| Weight | 4 | 6 | 重量字符串（如 "001.23"） |
| WeightUnit | 10 | 2 | 单位："kg" 或 "g" |
| BCC | 12 | 1 | 校验字节 |
| ETX | 13 | 1 | 固定 0x03 |
| EOT | 14 | 1 | 固定 0x04 |
| STA2 | 15 | 1 | 状态字节 |

### 解析示例

```csharp
bool parseWeightValue(byte[] data, out double weight)
{
    weight = 0;
    if (data.Length < 16) return false;

    // 验证帧头
    if (data[0] != 0x01 || data[1] != 0x02) return false;

    // 解析符号
    bool minus = (data[3] == 0x2D);

    // 解析重量值
    string weightStr = Encoding.ASCII.GetString(data, 4, 6);
    weight = double.Parse(weightStr);
    if (minus) weight *= -1;

    // 解析单位
    string unit = Encoding.ASCII.GetString(data, 10, 2);
    if (unit == "g") weight *= 0.001; // 克转千克

    return true;
}
```

## 3.4 重量触发识别流程

```
串口读取重量 → 判断重量是否稳定
  │
  ├── 重量 < 触发阈值 → 等待（秤上没东西）
  │
  ├── 重量 ≥ 触发阈值 且 稳定 → 通知AI识别
  │    │
  │    ├─ notifyAIWeightChange(weight)  // cmd=101, 通过5533端口
  │    │
  │    └─ AI服务自动识别 → 广播 cmd=200 结果
  │         └─ 收银软件收到识别结果 → 收银员确认
  │
  └── 重量从有变无 → 重置状态，准备下一轮
```

### 稳定性判断算法

```csharp
// 连续N次读取到相同重量（精度0.0001内）则认为稳定
double TRIGGER_VAL = 0.01;    // 触发阈值（kg）
int STABLE_COUNT = 5;         // 稳定次数
double PRECISION = 0.0001;    // 重量比较精度

List<(double weight, int count)> weightHistory = new List<(double, int)>();

void OnWeightRead(double weight)
{
    // 追加重量记录
    if (weightHistory.Count > 0 &&
        Math.Abs(weightHistory.Last().weight - weight) < PRECISION)
    {
        var last = weightHistory.Last();
        if (last.count < STABLE_COUNT)
            weightHistory[weightHistory.Count - 1] = (last.weight, last.count + 1);
    }
    else
    {
        weightHistory.Add((weight, 1));
    }
}

bool IsStable() => weightHistory.Count > 0 &&
                   weightHistory.Last().count >= STABLE_COUNT;

bool IsWeightValid() => currentWeight > TRIGGER_VAL;
```

## 3.5 C# 完整示例：电子秤重量读取器

```csharp
using System;
using System.Collections.Generic;
using System.IO.Ports;
using System.Threading;

namespace SFAI
{
    class ScaleWeightReader
    {
        private bool m_bStop;
        private string m_port;
        private int m_rate;
        private double m_weight;
        private SerialPort m_serialPort;

        public delegate void UpdateWeightDelegate(double weight);
        public event UpdateWeightDelegate OnWeightChanged;

        public ScaleWeightReader(string port, int rate)
        {
            m_port = port;
            m_rate = rate;
            m_bStop = false;
        }

        public void Stop() => m_bStop = true;

        public void Open()
        {
            m_serialPort = new SerialPort();
            m_serialPort.PortName = m_port;
            m_serialPort.BaudRate = m_rate;
            m_serialPort.DataBits = 8;
            m_serialPort.Parity = Parity.None;
            m_serialPort.StopBits = StopBits.One;
            m_serialPort.DataReceived += OnDataReceived;
            m_serialPort.Open();
        }

        private void OnDataReceived(object sender, SerialDataReceivedEventArgs e)
        {
            int num = m_serialPort.BytesToRead;
            byte[] buffer = new byte[num];
            m_serialPort.Read(buffer, 0, num);
            m_serialPort.DiscardInBuffer();

            if (ParseOS2Weight(buffer, out double weight))
            {
                m_weight = weight;
                OnWeightChanged?.Invoke(weight);
            }
        }

        private bool ParseOS2Weight(byte[] data, out double weight)
        {
            weight = 0;
            if (data.Length < 16) return false;
            if (data[0] != 0x01 || data[1] != 0x02) return false;

            bool minus = (data[3] == 0x2D);
            string weightStr = System.Text.Encoding.ASCII.GetString(data, 4, 6);
            weight = double.Parse(weightStr);
            if (minus) weight *= -1;

            string unit = System.Text.Encoding.ASCII.GetString(data, 10, 2);
            if (unit == "g") weight *= 0.001;

            return true;
        }

        // 持续读取线程（备选方案，当DataReceived不可用时）
        public void ReadLoop()
        {
            while (!m_bStop)
            {
                try
                {
                    // 读取并解析重量
                    OnWeightChanged?.Invoke(m_weight);
                }
                catch { }
                Thread.Sleep(50);
            }
        }
    }
}
```

## 3.6 串口异常处理

| 异常 | 原因 | 处理 |
|------|------|------|
| 重量 < -10 | 电子秤异常（未连接/断线） | 显示"电子秤异常"，尝试重新打开串口 |
| 连续5次解析失败 | 串口数据错乱 | 关闭串口重新打开 |
| 串口被占用 | 其他程序占用 | 提示用户关闭占用程序 |

```csharp
// 异常重连机制
int errorCount = 0;
void OnWeightRead(double weight)
{
    if (weight < -10)
    {
        // 电子秤异常
        errorCount++;
        if (errorCount > 5)
        {
            m_serialPort.Close();
            Thread.Sleep(500);
            Open(); // 重新打开
            errorCount = 0;
        }
        return;
    }
    errorCount = 0;
    // 正常处理...
}
```
