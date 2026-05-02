{ L2LoginClient - Lineage 2 Login Server Client
  Handles full login authentication chain:
  Init -> AuthLogin -> ServerList -> PlayOk }

unit L2LoginClient;

interface

uses
  System.SysUtils, System.Classes, System.Net.Socket,
  System.Generics.Collections, L2Crypt, L2Packet;

type
  TByteArray = array of Byte;

  TL2ServerInfo = record
    ServerID: Integer;
    Host: string;
    Port: Integer;
    AgeLimit: Integer;
    PvP: Boolean;
    CurrentPlayers: Integer;
    MaxPlayers: Integer;
    Status: Integer;
    ServerType: Integer;
    Brackets: Boolean;
  end;

  TLoginResult = record
    Success: Boolean;
    Error: string;
    LoginOk1: Cardinal;
    LoginOk2: Cardinal;
    PlayOk1: Cardinal;
    PlayOk2: Cardinal;
    Servers: TArray<TL2ServerInfo>;
  end;

  TL2LoginClient = class
  private
    FSocket: TSocket;
    FHost: string;
    FPort: Integer;
    FCrypt: TLoginCrypt;
    FRSAModulus: TByteArray;
    FSessionID: Cardinal;
    FLoginOk1: Cardinal;
    FLoginOk2: Cardinal;
    FPlayOk1: Cardinal;
    FPlayOk2: Cardinal;
    FServers: TArray<TL2ServerInfo>;
    FConnected: Boolean;

    function ReceivePacket: TByteArray;
    procedure SendPacket(const Data: TByteArray);
    function HandleInit(const Data: TByteArray): Boolean;
    function HandleLoginOk(const Data: TByteArray): Boolean;
    function HandleServerList(const Data: TByteArray): Boolean;
    function HandlePlayOk(const Data: TByteArray): Boolean;
    function HandleLoginFail(const Data: TByteArray): string;
    function BuildAuthPacket(const Username, Password: string): TByteArray;
    function BuildServerSelectPacket(ServerID: Integer): TByteArray;
  public
    constructor Create(const Host: string; Port: Integer);
    destructor Destroy; override;

    function Connect: Boolean;
    function Authenticate(const Username, Password: string): TLoginResult;
    function SelectServer(ServerID: Integer): TLoginResult;
    procedure Disconnect;

    property Connected: Boolean read FConnected;
    property Servers: TArray<TL2ServerInfo> read FServers;
    property LoginOk1: Cardinal read FLoginOk1;
    property LoginOk2: Cardinal read FLoginOk2;
    property PlayOk1: Cardinal read FPlayOk1;
    property PlayOk2: Cardinal read FPlayOk2;
  end;

const
  { Login Server Opcodes }
  LS_INIT = $00;
  LS_LOGIN_FAIL = $01;
  LS_LOGIN_OK = $03;
  LS_SERVER_LIST = $04;
  LS_PLAY_OK = $07;

  { Client Opcodes }
  LC_AUTH_LOGIN = $00;
  LC_SERVER_LOGIN = $02;
  LC_REQUEST_SERVER_LIST = $05;

implementation

constructor TL2LoginClient.Create(const Host: string; Port: Integer);
begin
  inherited Create;
  FHost := Host;
  FPort := Port;
  FCrypt := TLoginCrypt.Create;
  FConnected := False;
end;

destructor TL2LoginClient.Destroy;
begin
  Disconnect;
  FCrypt.Free;
  inherited;
end;

function TL2LoginClient.Connect: Boolean;
begin
  try
    FSocket := TSocket.Create(TSocketType.TCP);
    FSocket.Connect(TNetEndpoint.Create(TIPAddress.Create(FHost), FPort));
    FConnected := True;

    { Receive Init packet (unencrypted) }
    var InitData := ReceivePacket;
    if Length(InitData) > 0 then
      Result := HandleInit(InitData)
    else
      Result := False;
  except
    on E: Exception do
    begin
      FConnected := False;
      Result := False;
    end;
  end;
end;

function TL2LoginClient.Authenticate(const Username, Password: string): TLoginResult;
begin
  Result.Success := False;

  if not FConnected then
  begin
    if not Connect then
    begin
      Result.Error := 'Connection failed';
      Exit;
    end;
  end;

  { Send AuthLogin packet }
  var AuthPacket := BuildAuthPacket(Username, Password);
  SendPacket(AuthPacket);

  { Receive response }
  var Response := ReceivePacket;
  if Length(Response) = 0 then
  begin
    Result.Error := 'No response from server';
    Exit;
  end;

  var Opcode := Response[0];
  case Opcode of
    LS_LOGIN_OK:
    begin
      HandleLoginOk(Response);

      { Request server list }
      var PW := TPacketWriter.Create;
      try
        PW.WriteByte(LC_REQUEST_SERVER_LIST);
        PW.WriteDWord(FLoginOk1);
        PW.WriteDWord(FLoginOk2);
        SendPacket(PW.GetData);
      finally
        PW.Free;
      end;

      { Receive server list }
      Response := ReceivePacket;
      if (Length(Response) > 0) and (Response[0] = LS_SERVER_LIST) then
        HandleServerList(Response);

      Result.Success := True;
      Result.LoginOk1 := FLoginOk1;
      Result.LoginOk2 := FLoginOk2;
      Result.Servers := FServers;
    end;
    LS_LOGIN_FAIL:
    begin
      Result.Error := HandleLoginFail(Response);
    end;
  else
    Result.Error := Format('Unknown response opcode: $%02X', [Opcode]);
  end;
end;

function TL2LoginClient.SelectServer(ServerID: Integer): TLoginResult;
begin
  Result.Success := False;
  Result.LoginOk1 := FLoginOk1;
  Result.LoginOk2 := FLoginOk2;
  Result.Servers := FServers;

  var SelectPacket := BuildServerSelectPacket(ServerID);
  SendPacket(SelectPacket);

  var Response := ReceivePacket;
  if Length(Response) = 0 then
  begin
    Result.Error := 'No response from server';
    Exit;
  end;

  if Response[0] = LS_PLAY_OK then
  begin
    HandlePlayOk(Response);
    Result.Success := True;
    Result.PlayOk1 := FPlayOk1;
    Result.PlayOk2 := FPlayOk2;
  end
  else if Response[0] = LS_LOGIN_FAIL then
    Result.Error := HandleLoginFail(Response)
  else
    Result.Error := Format('Unexpected response: $%02X', [Response[0]]);
end;

procedure TL2LoginClient.Disconnect;
begin
  if FConnected then
  begin
    try
      FSocket.Close;
    except
    end;
    FConnected := False;
  end;
end;

function TL2LoginClient.ReceivePacket: TByteArray;
var
  Header: array[0..1] of Byte;
  PacketLen: Integer;
  BytesRead: Integer;
begin
  SetLength(Result, 0);
  try
    BytesRead := FSocket.Receive(Header, 0, 2);
    if BytesRead < 2 then
      Exit;

    PacketLen := Integer(Header[0]) or (Integer(Header[1]) shl 8) - 2;
    if PacketLen <= 0 then
      Exit;

    SetLength(Result, PacketLen);
    BytesRead := 0;
    while BytesRead < PacketLen do
    begin
      var N := FSocket.Receive(Result, BytesRead, PacketLen - BytesRead);
      if N <= 0 then
        Break;
      Inc(BytesRead, N);
    end;

    { Decrypt if not Init packet }
    if Length(Result) > 0 then
      Result := FCrypt.DecryptServerPacket(Result);
  except
  end;
end;

procedure TL2LoginClient.SendPacket(const Data: TByteArray);
var
  Encrypted: TByteArray;
  Packet: TByteArray;
  TotalLen: Word;
begin
  Encrypted := FCrypt.EncryptClientPacket(Data);
  TotalLen := Word(Length(Encrypted) + 2);
  SetLength(Packet, TotalLen);
  Packet[0] := Byte(TotalLen and $FF);
  Packet[1] := Byte(TotalLen shr 8);
  Move(Encrypted[0], Packet[2], Length(Encrypted));
  FSocket.Send(Packet, 0, Length(Packet));
end;

function TL2LoginClient.HandleInit(const Data: TByteArray): Boolean;
var
  Reader: TPacketReader;
  ScrambledKey: TByteArray;
  BlowfishKey: TByteArray;
begin
  Result := False;
  Reader := TPacketReader.Create(Data);
  try
    if Reader.ReadByte <> LS_INIT then
      Exit;

    FSessionID := Reader.ReadDWord;

    { Protocol version }
    Reader.ReadDWord;

    { RSA modulus (128 bytes, scrambled) }
    ScrambledKey := Reader.ReadBytes(128);
    FRSAModulus := UnscrambleRSAKey(ScrambledKey);

    { Blowfish key (16 bytes) }
    BlowfishKey := Reader.ReadBytes(16);
    FCrypt.SetKey(BlowfishKey);

    Result := True;
  finally
    Reader.Free;
  end;
end;

function TL2LoginClient.HandleLoginOk(const Data: TByteArray): Boolean;
var
  Reader: TPacketReader;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1); { opcode }
    FLoginOk1 := Reader.ReadDWord;
    FLoginOk2 := Reader.ReadDWord;
    Result := True;
  finally
    Reader.Free;
  end;
end;

function TL2LoginClient.HandleServerList(const Data: TByteArray): Boolean;
var
  Reader: TPacketReader;
  Count, I: Integer;
  Server: TL2ServerInfo;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1); { opcode }
    Count := Reader.ReadByte;
    Reader.Skip(1); { last server }
    SetLength(FServers, Count);

    for I := 0 to Count - 1 do
    begin
      Server.ServerID := Reader.ReadByte;

      { IP address (4 bytes) }
      var IP1 := Reader.ReadByte;
      var IP2 := Reader.ReadByte;
      var IP3 := Reader.ReadByte;
      var IP4 := Reader.ReadByte;
      Server.Host := Format('%d.%d.%d.%d', [IP1, IP2, IP3, IP4]);

      Server.Port := Reader.ReadSignedDWord;
      Server.AgeLimit := Reader.ReadByte;
      Server.PvP := Reader.ReadByte = 1;
      Server.CurrentPlayers := Reader.ReadWord;
      Server.MaxPlayers := Reader.ReadWord;
      Server.Status := Reader.ReadByte;
      Server.ServerType := Reader.ReadSignedDWord;
      Server.Brackets := Reader.ReadByte = 1;
      FServers[I] := Server;
    end;
    Result := True;
  finally
    Reader.Free;
  end;
end;

function TL2LoginClient.HandlePlayOk(const Data: TByteArray): Boolean;
var
  Reader: TPacketReader;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1);
    FPlayOk1 := Reader.ReadDWord;
    FPlayOk2 := Reader.ReadDWord;
    Result := True;
  finally
    Reader.Free;
  end;
end;

function TL2LoginClient.HandleLoginFail(const Data: TByteArray): string;
var
  Reader: TPacketReader;
  Reason: Integer;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1);
    Reason := Reader.ReadDWord;
    case Reason of
      1: Result := 'System error';
      2: Result := 'Invalid password';
      3: Result := 'Invalid username or password';
      4: Result := 'Access denied';
      5: Result := 'Account in use';
      7: Result := 'Account banned';
      9: Result := 'Server overloaded';
      16: Result := 'Server maintenance';
    else
      Result := Format('Unknown error code: %d', [Reason]);
    end;
  finally
    Reader.Free;
  end;
end;

function TL2LoginClient.BuildAuthPacket(const Username, Password: string): TByteArray;
var
  AuthBlock: TByteArray;
  I: Integer;
  PW: TPacketWriter;
begin
  { Build 128-byte auth block for RSA encryption }
  SetLength(AuthBlock, 128);
  FillChar(AuthBlock[0], 128, 0);

  { Username at offset 0x5E (94), max 14 bytes }
  for I := 1 to Min(Length(Username), 14) do
    AuthBlock[$5E + I - 1] := Byte(Username[I]);

  { Password at offset 0x6C (108), max 16 bytes }
  for I := 1 to Min(Length(Password), 16) do
    AuthBlock[$6C + I - 1] := Byte(Password[I]);

  { RSA encrypt the auth block }
  var EncryptedBlock := RSAEncryptBlock(AuthBlock, FRSAModulus);

  PW := TPacketWriter.Create;
  try
    PW.WriteByte(LC_AUTH_LOGIN);
    PW.WriteBytes(EncryptedBlock);
    PW.WriteDWord(FSessionID);
    PW.WriteDWord(0); { ggauth }
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    PW.WriteDWord(0);
    Result := PW.GetData;
  finally
    PW.Free;
  end;
end;

function TL2LoginClient.BuildServerSelectPacket(ServerID: Integer): TByteArray;
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(LC_SERVER_LOGIN);
    PW.WriteByte(Byte(ServerID));
    PW.WriteDWord(FLoginOk1);
    PW.WriteDWord(FLoginOk2);
    Result := PW.GetData;
  finally
    PW.Free;
  end;
end;

end.
