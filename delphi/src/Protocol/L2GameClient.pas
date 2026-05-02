{ L2GameClient - Lineage 2 Game Server Client
  Handles game server protocol: CryptInit, AuthLogin, CharSelect, EnterWorld,
  and all game-play packet sending/receiving. }

unit L2GameClient;

interface

uses
  System.SysUtils, System.Classes, System.Net.Socket, System.Threading,
  System.Generics.Collections, L2Crypt, L2Packet;

type
  TByteArray = array of Byte;

  { Game server opcodes (server -> client) }
  TGameServerOpcode = (
    gsoUserInfo        = $32,
    gsoCharInfo        = $31,
    gsoNpcInfo         = $0C,
    gsoStatusUpdate    = $18,
    gsoMoveToLocation  = $2F,
    gsoStopMove        = $59,
    gsoDie             = $00,
    gsoRevive          = $01,
    gsoTargetSelected  = $29,
    gsoTargetUnselected = $2A,
    gsoDeleteObject    = $12,
    gsoItemList        = $27,
    gsoSkillList       = $5F,
    gsoSay2            = $4A,
    gsoSystemMessage   = $64,
    gsoDropItem        = $16,
    gsoCryptInit       = $2E,
    gsoCharSelectInfo  = $09,
    gsoCharSelected    = $15,
    gsoActionFailed    = $48
  );

  { Client opcodes (client -> server) }
  TGameClientOpcode = (
    gcoProtocolVersion = $0E,
    gcoAuthLogin       = $2B,
    gcoCharSelect      = $12,
    gcoEnterWorld      = $11,
    gcoMoveTo          = $01,
    gcoAttack          = $04,
    gcoAction          = $1F,
    gcoUseSkill        = $39,
    gcoUseItem         = $19,
    gcoSay2            = $49,
    gcoBypass          = $23,
    gcoLogout          = $09,
    gcoRequestRestart  = $57,
    gcoSocialAction    = $1B,
    gcoCancelTarget    = $48,
    gcoPickUpItem      = $17,
    gcoTargetCancel    = $48,
    gcoStopMove        = $47
  );

  TCharacterInfo = record
    Name: string;
    CharID: Cardinal;
    LoginName: string;
    SessionID: Cardinal;
    ClanID: Cardinal;
    Sex: Integer;
    Race: Integer;
    ClassID: Integer;
    X, Y, Z: Integer;
    HP, MP: Double;
    SP: Cardinal;
    Exp: UInt64;
    Level: Integer;
  end;

  TPacketHandler = procedure(Reader: TPacketReader) of object;

  TL2GameClient = class
  private
    FSocket: TSocket;
    FHost: string;
    FPort: Integer;
    FCrypt: TGameCrypt;
    FConnected: Boolean;
    FSessionID1: Cardinal;
    FSessionID2: Cardinal;
    FLoginOk1: Cardinal;
    FLoginOk2: Cardinal;
    FPlayOk1: Cardinal;
    FPlayOk2: Cardinal;
    FCharacters: TArray<TCharacterInfo>;
    FHandlers: TDictionary<Byte, TList<TPacketHandler>>;
    FRunning: Boolean;

    function ReceivePacket: TByteArray;
    procedure SendRawPacket(const Data: TByteArray);
    procedure HandleCryptInit(const Data: TByteArray);
    procedure HandleCharSelectInfo(const Data: TByteArray);
    procedure HandleCharSelected(const Data: TByteArray);
    procedure DispatchPacket(const Data: TByteArray);
  public
    constructor Create(const Host: string; Port: Integer);
    destructor Destroy; override;

    function Connect: Boolean;
    procedure SetSessionKeys(LoginOk1, LoginOk2, PlayOk1, PlayOk2: Cardinal);
    procedure RegisterHandler(Opcode: Byte; Handler: TPacketHandler);
    function SelectCharacter(Index: Integer): Boolean;
    procedure EnterWorld;
    procedure StartPacketLoop;
    procedure StopPacketLoop;
    procedure Disconnect;

    { Game action packets }
    procedure SendMoveTo(X, Y, Z: Integer);
    procedure SendAttack(TargetOID: Cardinal; X, Y, Z: Integer);
    procedure SendAction(TargetOID: Cardinal; X, Y, Z: Integer; ActionType: Byte = 0);
    procedure SendUseSkill(SkillID: Integer; CtrlPressed, ShiftPressed: Boolean);
    procedure SendUseItem(ObjectID: Cardinal; ForceAttack: Boolean = False);
    procedure SendSay(const Text: string; ChatType: Integer);
    procedure SendBypass(const Command: string);
    procedure SendPickUp(ObjectID: Cardinal);
    procedure SendCancelTarget;
    procedure SendLogout;
    procedure SendRequestRestart;

    property Connected: Boolean read FConnected;
    property Characters: TArray<TCharacterInfo> read FCharacters;
    property Running: Boolean read FRunning;
  end;

const
  PROTOCOL_VERSION = 746; { High Five }

implementation

constructor TL2GameClient.Create(const Host: string; Port: Integer);
begin
  inherited Create;
  FHost := Host;
  FPort := Port;
  FCrypt := TGameCrypt.Create;
  FHandlers := TDictionary<Byte, TList<TPacketHandler>>.Create;
  FConnected := False;
  FRunning := False;
end;

destructor TL2GameClient.Destroy;
var
  Pair: TPair<Byte, TList<TPacketHandler>>;
begin
  Disconnect;
  for Pair in FHandlers do
    Pair.Value.Free;
  FHandlers.Free;
  FCrypt.Free;
  inherited;
end;

function TL2GameClient.Connect: Boolean;
var
  PW: TPacketWriter;
begin
  Result := False;
  try
    FSocket := TSocket.Create(TSocketType.TCP);
    FSocket.Connect(TNetEndpoint.Create(TIPAddress.Create(FHost), FPort));
    FConnected := True;

    { Send ProtocolVersion packet (unencrypted) }
    PW := TPacketWriter.Create;
    try
      PW.WriteByte(Byte(gcoProtocolVersion));
      PW.WriteDWord(PROTOCOL_VERSION);
      SendRawPacket(PW.GetData);
    finally
      PW.Free;
    end;

    { Receive CryptInit }
    var Response := ReceivePacket;
    if (Length(Response) > 0) and (Response[0] = Byte(gsoCryptInit)) then
    begin
      HandleCryptInit(Response);
      Result := True;
    end;

    { Send AuthLogin }
    if Result then
    begin
      PW := TPacketWriter.Create;
      try
        PW.WriteByte(Byte(gcoAuthLogin));
        PW.WriteString('');  { account name }
        PW.WriteDWord(FPlayOk2);
        PW.WriteDWord(FPlayOk1);
        PW.WriteDWord(FLoginOk1);
        PW.WriteDWord(FLoginOk2);
        PW.WriteDWord(1);    { unknown }
        SendRawPacket(PW.GetData);
      finally
        PW.Free;
      end;

      { Receive CharSelectInfo }
      Response := ReceivePacket;
      if (Length(Response) > 0) and (Response[0] = Byte(gsoCharSelectInfo)) then
        HandleCharSelectInfo(Response);
    end;
  except
    on E: Exception do
    begin
      FConnected := False;
      Result := False;
    end;
  end;
end;

procedure TL2GameClient.SetSessionKeys(LoginOk1, LoginOk2, PlayOk1, PlayOk2: Cardinal);
begin
  FLoginOk1 := LoginOk1;
  FLoginOk2 := LoginOk2;
  FPlayOk1 := PlayOk1;
  FPlayOk2 := PlayOk2;
end;

procedure TL2GameClient.RegisterHandler(Opcode: Byte; Handler: TPacketHandler);
var
  Handlers: TList<TPacketHandler>;
begin
  if not FHandlers.TryGetValue(Opcode, Handlers) then
  begin
    Handlers := TList<TPacketHandler>.Create;
    FHandlers.Add(Opcode, Handlers);
  end;
  Handlers.Add(Handler);
end;

function TL2GameClient.SelectCharacter(Index: Integer): Boolean;
var
  PW: TPacketWriter;
  Response: TByteArray;
begin
  Result := False;
  if not FConnected then
    Exit;

  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoCharSelect));
    PW.WriteDWord(Cardinal(Index));
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;

  Response := ReceivePacket;
  if (Length(Response) > 0) and (Response[0] = Byte(gsoCharSelected)) then
  begin
    HandleCharSelected(Response);
    Result := True;
  end;
end;

procedure TL2GameClient.EnterWorld;
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoEnterWorld));
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.StartPacketLoop;
var
  Data: TByteArray;
begin
  FRunning := True;
  while FRunning and FConnected do
  begin
    Data := ReceivePacket;
    if Length(Data) = 0 then
    begin
      if FConnected then
        Sleep(10);
      Continue;
    end;
    DispatchPacket(Data);
  end;
end;

procedure TL2GameClient.StopPacketLoop;
begin
  FRunning := False;
end;

procedure TL2GameClient.Disconnect;
begin
  FRunning := False;
  if FConnected then
  begin
    try
      FSocket.Close;
    except
    end;
    FConnected := False;
  end;
end;

function TL2GameClient.ReceivePacket: TByteArray;
var
  Header: array[0..1] of Byte;
  PacketLen, BytesRead: Integer;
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

    { Decrypt }
    if FCrypt.Enabled then
      Result := FCrypt.Decrypt(Result);
  except
  end;
end;

procedure TL2GameClient.SendRawPacket(const Data: TByteArray);
var
  Encrypted: TByteArray;
  Packet: TByteArray;
  TotalLen: Word;
begin
  if FCrypt.Enabled then
    Encrypted := FCrypt.Encrypt(Data)
  else
    Encrypted := Data;

  TotalLen := Word(Length(Encrypted) + 2);
  SetLength(Packet, TotalLen);
  Packet[0] := Byte(TotalLen and $FF);
  Packet[1] := Byte(TotalLen shr 8);
  Move(Encrypted[0], Packet[2], Length(Encrypted));
  FSocket.Send(Packet, 0, Length(Packet));
end;

procedure TL2GameClient.HandleCryptInit(const Data: TByteArray);
var
  Reader: TPacketReader;
  DynKey: TByteArray;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1); { opcode }
    Reader.Skip(1); { unknown }
    DynKey := Reader.ReadBytes(8);
    FCrypt.SetKey(DynKey);
  finally
    Reader.Free;
  end;
end;

procedure TL2GameClient.HandleCharSelectInfo(const Data: TByteArray);
var
  Reader: TPacketReader;
  Count, I: Integer;
  CharInfo: TCharacterInfo;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1); { opcode }
    Count := Reader.ReadDWord;
    SetLength(FCharacters, Count);

    for I := 0 to Count - 1 do
    begin
      CharInfo.Name := Reader.ReadString;
      CharInfo.CharID := Reader.ReadDWord;
      CharInfo.LoginName := Reader.ReadString;
      CharInfo.SessionID := Reader.ReadDWord;
      CharInfo.ClanID := Reader.ReadDWord;
      Reader.Skip(4); { builder level }
      CharInfo.Sex := Reader.ReadSignedDWord;
      CharInfo.Race := Reader.ReadSignedDWord;
      CharInfo.ClassID := Reader.ReadSignedDWord;
      Reader.Skip(4); { active }
      CharInfo.X := Reader.ReadSignedDWord;
      CharInfo.Y := Reader.ReadSignedDWord;
      CharInfo.Z := Reader.ReadSignedDWord;
      CharInfo.HP := Reader.ReadDouble;
      CharInfo.MP := Reader.ReadDouble;
      CharInfo.SP := Reader.ReadDWord;
      CharInfo.Exp := Reader.ReadQWord;
      CharInfo.Level := Reader.ReadSignedDWord;
      FCharacters[I] := CharInfo;

      { Skip remaining fields per character }
      Reader.Skip(128);
    end;
  finally
    Reader.Free;
  end;
end;

procedure TL2GameClient.HandleCharSelected(const Data: TByteArray);
var
  Reader: TPacketReader;
begin
  Reader := TPacketReader.Create(Data);
  try
    Reader.Skip(1);
    FSessionID1 := Reader.ReadDWord;
    FSessionID2 := Reader.ReadDWord;
  finally
    Reader.Free;
  end;
end;

procedure TL2GameClient.DispatchPacket(const Data: TByteArray);
var
  Opcode: Byte;
  Handlers: TList<TPacketHandler>;
  Handler: TPacketHandler;
  Reader: TPacketReader;
begin
  if Length(Data) = 0 then
    Exit;

  Opcode := Data[0];
  if FHandlers.TryGetValue(Opcode, Handlers) then
  begin
    for Handler in Handlers do
    begin
      Reader := TPacketReader.Create(Data);
      try
        Reader.Skip(1); { skip opcode }
        Handler(Reader);
      finally
        Reader.Free;
      end;
    end;
  end;
end;

{ ══════════════════════════════════════════════════════════════════
  Game Action Packets
  ══════════════════════════════════════════════════════════════════ }

procedure TL2GameClient.SendMoveTo(X, Y, Z: Integer);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoMoveTo));
    PW.WriteSignedDWord(X);
    PW.WriteSignedDWord(Y);
    PW.WriteSignedDWord(Z);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendAttack(TargetOID: Cardinal; X, Y, Z: Integer);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoAttack));
    PW.WriteDWord(TargetOID);
    PW.WriteSignedDWord(X);
    PW.WriteSignedDWord(Y);
    PW.WriteSignedDWord(Z);
    PW.WriteByte(0); { shift }
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendAction(TargetOID: Cardinal; X, Y, Z: Integer;
  ActionType: Byte);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoAction));
    PW.WriteDWord(TargetOID);
    PW.WriteSignedDWord(X);
    PW.WriteSignedDWord(Y);
    PW.WriteSignedDWord(Z);
    PW.WriteByte(ActionType);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendUseSkill(SkillID: Integer; CtrlPressed,
  ShiftPressed: Boolean);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoUseSkill));
    PW.WriteSignedDWord(SkillID);
    if CtrlPressed then PW.WriteByte(1) else PW.WriteByte(0);
    if ShiftPressed then PW.WriteByte(1) else PW.WriteByte(0);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendUseItem(ObjectID: Cardinal; ForceAttack: Boolean);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoUseItem));
    PW.WriteDWord(ObjectID);
    if ForceAttack then PW.WriteByte(1) else PW.WriteByte(0);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendSay(const Text: string; ChatType: Integer);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoSay2));
    PW.WriteSignedDWord(ChatType);
    PW.WriteString(Text);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendBypass(const Command: string);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoBypass));
    PW.WriteString(Command);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendPickUp(ObjectID: Cardinal);
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoPickUpItem));
    PW.WriteDWord(ObjectID);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendCancelTarget;
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoCancelTarget));
    PW.WriteByte(0);
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendLogout;
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoLogout));
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

procedure TL2GameClient.SendRequestRestart;
var
  PW: TPacketWriter;
begin
  PW := TPacketWriter.Create;
  try
    PW.WriteByte(Byte(gcoRequestRestart));
    SendRawPacket(PW.GetData);
  finally
    PW.Free;
  end;
end;

end.
