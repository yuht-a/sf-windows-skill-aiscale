unit SFAIHelper;

interface

uses
  Winapi.Windows, System.TypInfo, System.Generics.Collections, System.Classes, System.SysUtils,
  System.StrUtils, ScktComp, System.JSON, TLHelp32, SHELLAPI, IdHTTP, System.RegularExpressions;

const
  PREFIX : String = 'FEEE_';
  SUFFIX : String = '_EEEF';
  LOCALHOST : String = '127.0.0.1';
  EXENAME : String = 'SFScalePlugin.exe';
  PORT : Integer = 5566;     // 命令端口
  AUTOPORT : Integer = 5533; // 自动触发端口

type
  /// <summary>所有命令枚举</summary>
  ServerCmd = (
    INITAI = 100,              // 初始化AI
    WEIGHTCHANGED = 101,       // 重量变化
    SHOWACITVEWND = 102,       // 显示激活窗口
    SHOWOPTIONWND = 103,       // 显示设置窗口
    RECOGNIZE = 200,           // 识别
    CONFIRM = 201,             // 反馈（学习）
    ACTIVE = 202,              // 激活
    ISACTIVE = 203,            // 检测激活状态
    GETONEPIC = 204,           // 获取当前捕捉图片
    SETAREA = 205,             // 设置标定范围（矩形）
    GETAREA = 206,             // 获取标定范围（矩形）
    REMOVEFEATURE = 207,       // 清除学习特征
    DEACTIVATE = 208,          // 解绑设备
    VERSION = 209,             // 查询版本号
    INITCAMERA = 210,          // 初始化摄像头
    EXPORTFTDB = 211,          // 导出学习文件
    IMPORTFTDB = 212,          // 导入学习文件
    PRODSAMPLE = 213,          // 获取商品示例图片
    SETAREA2 = 214,            // 设置标定范围（4点）
    GETAREA2 = 215,            // 获取标定范围（4点）
    LEARN = 216,               // 主动学习
    CLEAN = 217,               // 特征清理
    CAMERALIST = 218,          // 获取摄像头列表
    QUIT = 219,                // 退出服务
    UPDATEPRODS = 220,         // 同步商品信息（匹配基础库）
    ALLPRODUCTS = 221,         // 获取所有学习过的商品
    SETPARAM = 222,            // 修改算法参数
    DEVICESTATUS = 223,        // 设备状态
    PRODSAMPLELINKS = 224,     // 批量获取商品图片链接
    GETAIUSEDCARMEAINFO = 225, // 获取AI使用的摄像头信息
    ADDAUTORUN = 226,          // 添加开机自启
    LANPULLDATA = 227          // 局域网数据同步
  );

  TSendAndRevCallFunction = procedure (value: string) of object;

  /// <summary>TCP Socket方式帮助类</summary>
  TSFAIHelpers = class(TThread)
    m_appAuth: string;
    m_exeFullPath: string;
    m_RequestID: string;
    m_stop: Boolean;
    m_socket: TClientSocket;
    m_autoTrigggerSocket: TClientSocket;
    m_sendInfo: TSendAndRevCallFunction;
    m_reveivedInfo: TSendAndRevCallFunction;
    m_logInfo: TSendAndRevCallFunction;
    m_Connected: Boolean;
  public
    constructor Create(appAuth, exeFullPath: string);
    destructor Destroy; override;

    /// <summary>初始化AI服务（必须首先调用）</summary>
    function initAI(): Boolean; virtual;
    /// <summary>识别商品</summary>
    function recongnize(topk: Integer): Boolean;
    /// <summary>反馈学习（确认）</summary>
    function confirm(code, name: string): Boolean;
    /// <summary>匹配基础库</summary>
    function matchBasicModel(products: TDictionary<string, string>): Boolean;
    /// <summary>显示设置</summary>
    function showSetting(): Boolean;
    /// <summary>导出学习数据</summary>
    function exportLearnData(sPath: string): Boolean;
    /// <summary>导入学习数据</summary>
    function importLearnData(sPath: string): Boolean;
    /// <summary>清除学习数据</summary>
    function cleanLearnData(code: string = ''): Boolean;
    /// <summary>获取商品图片链接</summary>
    function getAllProductImage(oProductNames: TList<string>): Boolean;
    /// <summary>获取AI使用的摄像头信息</summary>
    function getUsedCamearInfo(): Boolean;
    /// <summary>局域网同步学习数据</summary>
    function LanSyncLearnData(host: string): Boolean;
    /// <summary>主动学习（图片文件）</summary>
    function LearnPicture(code, name, imageFile: string): Boolean;
    /// <summary>通知AI重量变化</summary>
    procedure notifyAIWeightChange(weight: double);
  protected
    procedure Execute; override;
  protected
    procedure stop();
    function request(cmd: TJSONObject): Boolean; virtual;
    function serverIsRunning(ExeFileName: string): Boolean;
    function killProcess(ExeFileName: string): Integer;
    function tryConnecting(times: Integer): Boolean;
    procedure ClientSocketRead(Sender: TObject; Socket: TCustomWinSocket);
    procedure ClientSocketConnect(Sender: TObject; Socket: TCustomWinSocket);
    procedure ClientSocketConnecting(Sender: TObject; Socket: TCustomWinSocket);
    procedure ClientSocketDisconnect(Sender: TObject; Socket: TCustomWinSocket);
    procedure ClientSocketError(Sender: TObject; Socket: TCustomWinSocket; ErrorEvent: TErrorEvent; var ErrorCode: Integer);
  end;

  /// <summary>HTTP方式帮助类</summary>
  TSFHTTPAIHelpers = class(TSFAIHelpers)
  public
    function initAI(): Boolean; override;
    constructor Create(appAuth, exeFullPath: string);
    destructor Destroy; override;
  protected
    function request(cmd: TJSONObject): Boolean; override;
  end;

implementation

{ TSFAIHelpers }

function TSFAIHelpers.cleanLearnData(code: string): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.CLEAN)));
  if not code.IsEmpty then
    jsonobj.AddPair('code', code);
  result := request(jsonobj);
end;

procedure TSFAIHelpers.ClientSocketConnect(Sender: TObject; Socket: TCustomWinSocket);
begin
  if assigned(m_reveivedInfo) then
    m_reveivedInfo('ONCONNECTED');
end;

procedure TSFAIHelpers.ClientSocketConnecting(Sender: TObject; Socket: TCustomWinSocket);
begin
end;

procedure TSFAIHelpers.ClientSocketDisconnect(Sender: TObject; Socket: TCustomWinSocket);
begin
end;

procedure TSFAIHelpers.ClientSocketError(Sender: TObject; Socket: TCustomWinSocket; ErrorEvent: TErrorEvent; var ErrorCode: Integer);
begin
end;

procedure TSFAIHelpers.ClientSocketRead(Sender: TObject; Socket: TCustomWinSocket);
var
  iLength, iStart, iRevCount, iReceived: Integer;
  buff: array of byte;
  sTotal, sTemp: STRING;
  matches: TMatchCollection;
  match: TMatch;
  oResObj: TJSONObject;
  cmdID: Integer;
begin
  iLength := Socket.ReceiveLength;
  if iLength <= 0 then exit;

  iStart := 0;
  SetLength(buff, iLength);

  while iLength > 0 do
  begin
    iReceived := m_socket.Socket.ReceiveBuf(buff[iStart], iLength);
    iStart := iStart + iReceived;
    iLength := iLength - iStart;
  end;

  SetString(sTotal, PAnsiChar(@buff[0]), Length(buff));
  // 解析 FEEE_..._EEEF 帧
  matches := TRegEx.Matches(sTotal, 'FEEE_[\s\S]*?_EEEF');
  for match in matches do
  begin
    sTemp := match.Value;
    sTemp := ReplaceStr(sTemp, 'FEEE_', '');
    sTemp := ReplaceStr(sTemp, '_EEEF', '');
    sTemp := TrimLeft(TrimRight(sTemp));

    if assigned(m_reveivedInfo) then m_reveivedInfo(sTemp);
    if assigned(m_logInfo) then m_logInfo(FormatDateTime('yyyy-mm-dd hh:mm:ss', Now) + sTemp);

    oResObj := TJSONObject.ParseJSONValue(sTemp) as TJSONObject;
    if (oResObj <> nil) and (not oResObj.Null) then
    begin
      if (oResObj.GetValue('cmd').TryGetValue(cmdID)) and (cmdID = 200) then
        m_RequestID := oResObj.GetValue('requestId').Value;
    end;
  end;
end;

function TSFAIHelpers.confirm(code, name: string): Boolean;
var
  jsonobj, dataobj: TJSONObject;
begin
  if m_RequestID = '' then begin result := false; exit; end;

  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.CONFIRM)));
  jsonobj.AddPair('requestId', m_RequestID);

  dataobj := TJSONObject.Create;
  dataobj.AddPair('code', code);
  dataobj.AddPair('name', name);
  jsonobj.AddPair('data', dataobj);

  result := request(jsonobj);
  m_RequestID := '';
end;

constructor TSFAIHelpers.Create(appAuth, exeFullPath: string);
begin
  inherited Create(True);
  m_appAuth := appAuth;
  m_exeFullPath := exeFullPath;
  m_stop := false;
  m_socket := nil;
  m_autoTrigggerSocket := nil;
  m_Connected := false;
end;

destructor TSFAIHelpers.Destroy;
begin
  inherited;
end;

procedure TSFAIHelpers.Execute;
begin
  inherited;
end;

function TSFAIHelpers.exportLearnData(sPath: string): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.EXPORTFTDB)));
  jsonobj.AddPair('outputDir', sPath);
  result := request(jsonobj);
end;

function ConcatenateListItems(AList: TList<string>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to AList.Count - 1 do
  begin
    Result := Result + AList[I];
    if I < AList.Count - 1 then Result := Result + ';';
  end;
end;

function TSFAIHelpers.getAllProductImage(oProductNames: TList<string>): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.PRODSAMPLELINKS)));
  jsonobj.AddPair('name', ConcatenateListItems(oProductNames));
  result := request(jsonobj);
end;

function TSFAIHelpers.getUsedCamearInfo: Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.GETAIUSEDCARMEAINFO)));
  result := request(jsonobj);
end;

function TSFAIHelpers.importLearnData(sPath: string): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.IMPORTFTDB)));
  jsonobj.AddPair('file', sPath);
  result := request(jsonobj);
end;

function TSFAIHelpers.initAI: Boolean;
var
  jsonobj: TJSONObject;
begin
  if not FileExists(m_exeFullPath) then begin result := False; exit; end;

  if not serverIsRunning(EXENAME) then
  begin
    ShellExecute(handle, 'open', PWideChar(m_exeFullPath), '', '', SW_SHOWNORMAL);
    Sleep(2000);
  end;

  if m_socket = nil then
  begin
    m_socket := TClientSocket.Create(nil);
    m_socket.Socket.ClientType := ctBlocking;
    m_socket.OnConnect := ClientSocketConnect;
    m_socket.OnConnecting := ClientSocketConnecting;
    m_socket.OnDisconnect := ClientSocketDisconnect;
    m_socket.OnError := ClientSocketError;
  end;

  if not tryConnecting(10) then
  begin
    killProcess(EXENAME);
    Sleep(3000);
    if not tryConnecting(10) then begin result := False; exit; end;
  end;

  // 查询版本
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.VERSION)));
  request(jsonobj);

  // 检测激活状态
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.ISACTIVE)));
  request(jsonobj);

  // 初始化AI
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.INITAI)));
  jsonobj.AddPair('withPic', TJSONFalse.Create);
  jsonobj.AddPair('appAuth', m_appAuth);
  jsonobj.AddPair('enableBaseLib', TJSONFalse.Create);
  result := request(jsonobj);
end;

function TSFAIHelpers.killProcess(ExeFileName: string): Integer;
const
  PROCESS_TERMINATE = $0001;
var
  ContinueLoop: Boolean;
  FSnapshotHandle: THandle;
  FProcessEntry32: TProcessEntry32;
begin
  Result := 0;
  FSnapshotHandle := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  FProcessEntry32.dwSize := SizeOf(FProcessEntry32);
  ContinueLoop := Process32First(FSnapshotHandle, FProcessEntry32);
  while Integer(ContinueLoop) <> 0 do
  begin
    if ((UpperCase(ExtractFileName(FProcessEntry32.szExeFile)) = UpperCase(ExeFileName)) or
        (UpperCase(FProcessEntry32.szExeFile) = UpperCase(ExeFileName))) then
      Result := Integer(TerminateProcess(
        OpenProcess(PROCESS_TERMINATE, BOOL(0), FProcessEntry32.th32ProcessID), 0));
    ContinueLoop := Process32Next(FSnapshotHandle, FProcessEntry32);
  end;
  CloseHandle(FSnapshotHandle);
end;

function TSFAIHelpers.LanSyncLearnData(host: string): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.LANPULLDATA)));
  jsonobj.AddPair('host', host);
  result := request(jsonobj);
end;

function TSFAIHelpers.LearnPicture(code, name, imageFile: string): Boolean;
var
  jsonobj: TJSONObject;
begin
  if code.IsEmpty or name.IsEmpty or imageFile.IsEmpty then begin result := false; exit; end;
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.LEARN)));
  jsonobj.AddPair('code', code);
  jsonobj.AddPair('name', name);
  jsonobj.AddPair('imageFile', imageFile);
  result := request(jsonobj);
end;

function TSFAIHelpers.matchBasicModel(products: TDictionary<string, string>): Boolean;
var
  jsonobj: TJSONObject;
  oAry: TJSONArray;
  product: TPair<string, string>;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.UPDATEPRODS)));
  jsonobj.AddPair('reset', TJSONFalse.Create);

  oAry := TJSONArray.Create(nil);
  for product in products do
    oAry.Add(TJSONObject.Create.AddPair(product.key, product.value));
  jsonobj.AddPair('data', oAry);

  result := request(jsonobj);
end;

procedure TSFAIHelpers.notifyAIWeightChange(weight: double);
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.WEIGHTCHANGED)));
  jsonobj.AddPair('weight', TJSONNumber.Create(weight));
  request(jsonobj);
end;

function TSFAIHelpers.recongnize(topk: Integer): Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.RECOGNIZE)));
  jsonobj.AddPair('topK', TJSONNumber.Create(topk));
  result := request(jsonobj);
end;

function TSFAIHelpers.request(cmd: TJSONObject): Boolean;
var
  sContent: string;
begin
  if (m_socket <> nil) and (m_socket.Socket.Connected) then
  begin
    sContent := PREFIX + cmd.ToString + SUFFIX;
    if assigned(m_sendInfo) then m_sendInfo(sContent);
    if assigned(m_logInfo) then m_logInfo(FormatDateTime('yyyy-mm-dd hh:mm:ss', Now) + sContent);
    m_socket.Socket.SendText(sContent);
    ClientSocketRead(Self, m_socket.Socket);
    result := true;
  end
  else
    result := False;
end;

function TSFAIHelpers.serverIsRunning(ExeFileName: string): Boolean;
const
  PROCESS_TERMINATE = $0001;
var
  ContinueLoop: BOOL;
  FSnapshotHandle: THandle;
  FProcessEntry32: TProcessEntry32;
begin
  result := False;
  FSnapshotHandle := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  FProcessEntry32.dwSize := Sizeof(FProcessEntry32);
  ContinueLoop := Process32First(FSnapshotHandle, FProcessEntry32);
  while integer(ContinueLoop) <> 0 do
  begin
    if ((UpperCase(ExtractFileName(FProcessEntry32.szExeFile)) = UpperCase(ExtractFileName(ExeFileName))) or
       (UpperCase(FProcessEntry32.szExeFile) = UpperCase(ExeFileName))) then
    begin
      Result := True;
      Break;
    end;
    ContinueLoop := Process32Next(FSnapshotHandle, FProcessEntry32);
  end;
  CloseHandle(FSnapshotHandle);
end;

function TSFAIHelpers.showSetting: Boolean;
var
  jsonobj: TJSONObject;
begin
  jsonobj := TJSONObject.Create;
  jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.SHOWOPTIONWND)));
  result := request(jsonobj);
end;

procedure TSFAIHelpers.stop;
begin
  m_stop := true;
end;

function TSFAIHelpers.tryConnecting(times: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to times do
  begin
    if not m_socket.Socket.Connected then
    begin
      try
        m_socket.Host := LOCALHOST;
        m_socket.Port := PORT;
        m_socket.Open;
      except
        continue;
      end;
    end
    else begin result := True; exit; end;
  end;
  result := m_socket.Socket.Connected;
end;

{ TSFHTTPAIHelpers — HTTP方式 }

constructor TSFHTTPAIHelpers.Create(appAuth, exeFullPath: string);
begin
  inherited Create(appAuth, exeFullPath);
end;

destructor TSFHTTPAIHelpers.Destroy;
begin
  inherited;
end;

function TSFHTTPAIHelpers.initAI: Boolean;
var
  I: Integer;
  jsonobj: TJSONObject;
begin
  if not FileExists(m_exeFullPath) then begin result := False; exit; end;

  if not serverIsRunning(EXENAME) then
  begin
    ShellExecute(handle, 'open', PWideChar(m_exeFullPath), '', '', SW_SHOWNORMAL);
    Sleep(2000);
  end;

  for I := 0 to 20 do
  begin
    jsonobj := TJSONObject.Create;
    jsonobj.AddPair('cmd', TJSONNumber.Create(Ord(ServerCmd.INITAI)));
    jsonobj.AddPair('withPic', TJSONFalse.Create);
    jsonobj.AddPair('appAuth', m_appAuth);
    jsonobj.AddPair('enableBaseLib', TJSONFalse.Create);
    if request(jsonobj) then begin result := true; exit; end;
  end;
  result := false;
end;

function TSFHTTPAIHelpers.request(cmd: TJSONObject): Boolean;
var
  IdHttp: TIdHTTP;
  Url: string;
  ResponseStream, RequestStream: TStringStream;
  sContent, ResponseStr: string;
  oResObj: TJSONObject;
  cmdID: Integer;
begin
  IdHttp := TIdHTTP.Create(nil);
  ResponseStream := TStringStream.Create('');
  RequestStream := TStringStream.Create('');
  try
    Url := 'http://127.0.0.1:5567/cmd/';
    try
      sContent := Utf8Encode(cmd.ToString);
      if assigned(m_sendInfo) then m_sendInfo(sContent);
      if assigned(m_logInfo) then m_logInfo(FormatDateTime('yyyy-mm-dd hh:mm:ss', Now) + sContent);

      RequestStream.WriteString(Utf8Encode(cmd.ToString));
      IdHttp.Post(Url, RequestStream, ResponseStream);
    except
      result := false;
      exit;
    end;

    ResponseStr := UTF8Decode(ResponseStream.DataString);
    if assigned(m_reveivedInfo) then m_reveivedInfo(ResponseStr);
    if assigned(m_logInfo) then m_logInfo(FormatDateTime('yyyy-mm-dd hh:mm:ss', Now) + ResponseStr);

    oResObj := TJSONObject.ParseJSONValue(ResponseStr) as TJSONObject;
    if (oResObj <> nil) and (not oResObj.Null) then
    begin
      if (oResObj.GetValue('cmd').TryGetValue(cmdID)) and (cmdID = 200) then
        m_RequestID := oResObj.GetValue('requestId').Value;
    end;
    result := true;
  finally
    IdHttp.Free;
    RequestStream.Free;
    ResponseStream.Free;
  end;
end;

end.
