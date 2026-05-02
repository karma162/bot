{ L2Engine - Main Bot Engine / Orchestrator
  Connects protocol, world model, and bot controller.
  Manages connection lifecycle, packet handlers, and bot behavior loop. }

unit L2Engine;

interface

uses
  System.SysUtils, System.Classes, System.Threading,
  System.Generics.Collections,
  L2Objects, L2World, L2Control, L2GameClient, L2LoginClient, L2Packet;

type
  TBotState = (bsDisconnected, bsLoggingIn, bsServerSelect,
    bsCharSelect, bsInGame, bsRunning, bsPaused);

  TBotConfig = record
    LoginHost: string;
    LoginPort: Integer;
    Username: string;
    Password: string;
    ServerID: Integer;
    CharIndex: Integer;
    GameHost: string;
    GamePort: Integer;
    AutoTarget: Boolean;
    AutoAttack: Boolean;
    AutoPickup: Boolean;
    AutoSoulshot: Boolean;
    SoulshotID: Integer;
    TargetRange: Integer;
    TargetZLimit: Integer;
    PickupRange: Integer;
    PickupZLimit: Integer;
    HPPotionPercent: Integer;
    HPPotionID: Integer;
    MPPotionPercent: Integer;
    MPPotionID: Integer;
    CombatSkills: TArray<Integer>;
    BuffSkills: TArray<Integer>;
    ReturnToSpot: Boolean;
    SpotX, SpotY, SpotZ: Integer;
    SpotRange: Integer;
  end;

  TLogEvent = procedure(Sender: TObject; const Msg: string) of object;
  TStateEvent = procedure(Sender: TObject; State: TBotState) of object;

  TL2BotEngine = class
  private
    FConfig: TBotConfig;
    FWorld: TGameWorld;
    FControl: TL2Control;
    FGameClient: TL2GameClient;
    FLoginClient: TL2LoginClient;
    FState: TBotState;
    FBotThread: TThread;
    FPacketThread: TThread;

    FOnLog: TLogEvent;
    FOnStateChange: TStateEvent;

    procedure Log(const Msg: string);
    procedure SetState(AState: TBotState);
    procedure RegisterPacketHandlers;
    procedure BotLoop;
    procedure CheckPotions;
    procedure HandleDeath;

    { Packet handlers }
    procedure OnUserInfo(Reader: TPacketReader);
    procedure OnCharInfo(Reader: TPacketReader);
    procedure OnNpcInfo(Reader: TPacketReader);
    procedure OnStatusUpdate(Reader: TPacketReader);
    procedure OnMoveToLocation(Reader: TPacketReader);
    procedure OnStopMove(Reader: TPacketReader);
    procedure OnDie(Reader: TPacketReader);
    procedure OnRevive(Reader: TPacketReader);
    procedure OnTargetSelected(Reader: TPacketReader);
    procedure OnTargetUnselected(Reader: TPacketReader);
    procedure OnDeleteObject(Reader: TPacketReader);
    procedure OnItemList(Reader: TPacketReader);
    procedure OnSkillList(Reader: TPacketReader);
    procedure OnSay2(Reader: TPacketReader);
    procedure OnDropItem(Reader: TPacketReader);
  public
    constructor Create;
    destructor Destroy; override;

    class function DefaultConfig: TBotConfig; static;

    function Login: Boolean;
    function SelectCharacter(Index: Integer = -1): Boolean;
    procedure StartBot;
    procedure StopBot;
    procedure Disconnect;

    property Config: TBotConfig read FConfig write FConfig;
    property World: TGameWorld read FWorld;
    property Control: TL2Control read FControl;
    property State: TBotState read FState;
    property GameClient: TL2GameClient read FGameClient;

    property OnLog: TLogEvent read FOnLog write FOnLog;
    property OnStateChange: TStateEvent read FOnStateChange write FOnStateChange;
  end;

implementation

uses
  Winapi.Windows;

constructor TL2BotEngine.Create;
begin
  inherited;
  FConfig := DefaultConfig;
  FWorld := TGameWorld.Create;
  FState := bsDisconnected;
end;

destructor TL2BotEngine.Destroy;
begin
  Disconnect;
  FControl.Free;
  FWorld.Free;
  inherited;
end;

class function TL2BotEngine.DefaultConfig: TBotConfig;
begin
  Result.LoginHost := '127.0.0.1';
  Result.LoginPort := 2106;
  Result.Username := '';
  Result.Password := '';
  Result.ServerID := 1;
  Result.CharIndex := 0;
  Result.GameHost := '';
  Result.GamePort := 7777;
  Result.AutoTarget := True;
  Result.AutoAttack := True;
  Result.AutoPickup := True;
  Result.AutoSoulshot := False;
  Result.SoulshotID := 0;
  Result.TargetRange := 2000;
  Result.TargetZLimit := 300;
  Result.PickupRange := 250;
  Result.PickupZLimit := 150;
  Result.HPPotionPercent := 50;
  Result.HPPotionID := 1539;
  Result.MPPotionPercent := 30;
  Result.MPPotionID := 728;
  Result.ReturnToSpot := True;
  Result.SpotX := 0;
  Result.SpotY := 0;
  Result.SpotZ := 0;
  Result.SpotRange := 2000;
end;

procedure TL2BotEngine.Log(const Msg: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Self, Msg);
end;

procedure TL2BotEngine.SetState(AState: TBotState);
begin
  FState := AState;
  if Assigned(FOnStateChange) then
    FOnStateChange(Self, AState);
end;

function TL2BotEngine.Login: Boolean;
var
  LoginResult: TLoginResult;
begin
  Result := False;
  SetState(bsLoggingIn);

  FLoginClient := TL2LoginClient.Create(FConfig.LoginHost, FConfig.LoginPort);
  try
    LoginResult := FLoginClient.Authenticate(FConfig.Username, FConfig.Password);
    if not LoginResult.Success then
    begin
      Log('Login failed: ' + LoginResult.Error);
      SetState(bsDisconnected);
      Exit;
    end;

    Log(Format('Login OK, %d servers available', [Length(LoginResult.Servers)]));
    SetState(bsServerSelect);

    LoginResult := FLoginClient.SelectServer(FConfig.ServerID);
    if not LoginResult.Success then
    begin
      Log('Server select failed: ' + LoginResult.Error);
      SetState(bsDisconnected);
      Exit;
    end;

    { Determine game server address }
    var Host := FConfig.GameHost;
    var Port := FConfig.GamePort;
    if Host = '' then
    begin
      for var Srv in LoginResult.Servers do
      begin
        if Srv.ServerID = FConfig.ServerID then
        begin
          Host := Srv.Host;
          Port := Srv.Port;
          Break;
        end;
      end;
    end;

    FLoginClient.Disconnect;

    { Connect to game server }
    FGameClient := TL2GameClient.Create(Host, Port);
    FGameClient.SetSessionKeys(
      LoginResult.LoginOk1, LoginResult.LoginOk2,
      LoginResult.PlayOk1, LoginResult.PlayOk2
    );
    RegisterPacketHandlers;

    if FGameClient.Connect then
    begin
      FControl.Free;
      FControl := TL2Control.Create(FWorld, FGameClient);
      SetState(bsCharSelect);
      Log(Format('Connected to game server %s:%d, %d characters',
        [Host, Port, Length(FGameClient.Characters)]));
      Result := True;
    end
    else
    begin
      Log('Game server connection failed');
      SetState(bsDisconnected);
    end;
  finally
    FLoginClient.Free;
    FLoginClient := nil;
  end;
end;

function TL2BotEngine.SelectCharacter(Index: Integer): Boolean;
var
  Idx: Integer;
begin
  Result := False;
  if FGameClient = nil then Exit;

  Idx := Index;
  if Idx < 0 then
    Idx := FConfig.CharIndex;

  if FGameClient.SelectCharacter(Idx) then
  begin
    if (Idx >= 0) and (Idx < Length(FGameClient.Characters)) then
    begin
      var CharInfo := FGameClient.Characters[Idx];
      FWorld.Me.Name := CharInfo.Name;
      FWorld.Me.ObjectID := CharInfo.CharID;
      FWorld.Me.ClassID := CharInfo.ClassID;
      FWorld.Me.Race := CharInfo.Race;
      FWorld.Me.Sex := CharInfo.Sex;
      FWorld.Me.X := CharInfo.X;
      FWorld.Me.Y := CharInfo.Y;
      FWorld.Me.Z := CharInfo.Z;
    end;

    FGameClient.EnterWorld;
    SetState(bsInGame);
    Log('Entered world as ' + FWorld.Me.Name);
    Result := True;
  end;
end;

procedure TL2BotEngine.StartBot;
begin
  SetState(bsRunning);

  if FConfig.ReturnToSpot and (FConfig.SpotX = 0) then
  begin
    FConfig.SpotX := FWorld.Me.X;
    FConfig.SpotY := FWorld.Me.Y;
    FConfig.SpotZ := FWorld.Me.Z;
  end;

  { Start packet reading thread }
  FPacketThread := TThread.CreateAnonymousThread(
    procedure
    begin
      FGameClient.StartPacketLoop;
    end
  );
  FPacketThread.FreeOnTerminate := True;
  FPacketThread.Start;

  { Start bot logic thread }
  FBotThread := TThread.CreateAnonymousThread(
    procedure
    begin
      BotLoop;
    end
  );
  FBotThread.FreeOnTerminate := True;
  FBotThread.Start;

  Log('Bot started');
end;

procedure TL2BotEngine.StopBot;
begin
  SetState(bsPaused);
  if FGameClient <> nil then
    FGameClient.StopPacketLoop;
  Log('Bot stopped');
end;

procedure TL2BotEngine.Disconnect;
begin
  StopBot;
  if FGameClient <> nil then
  begin
    FGameClient.SendLogout;
    FGameClient.Disconnect;
    FreeAndNil(FGameClient);
  end;
  FWorld.Reset;
  SetState(bsDisconnected);
  Log('Disconnected');
end;

procedure TL2BotEngine.BotLoop;
var
  Skill: TL2Skill;
  SkillID: Integer;
begin
  while FState = bsRunning do
  begin
    try
      if FWorld.Me.Dead then
      begin
        HandleDeath;
        Continue;
      end;

      CheckPotions;

      { Auto pickup }
      if FConfig.AutoPickup then
      begin
        if FControl.Pickup(FConfig.PickupRange, FConfig.PickupZLimit) > 0 then
          Continue;
      end;

      { Auto target }
      if FConfig.AutoTarget and (FWorld.Target = nil) then
        FControl.AutoTarget(FConfig.TargetRange, FConfig.TargetZLimit);

      { Combat }
      if (FWorld.Target <> nil) and (not FWorld.Target.Dead) then
      begin
        { Use combat skills }
        for SkillID in FConfig.CombatSkills do
        begin
          Skill := FWorld.GetSkillByID(SkillID);
          if (Skill <> nil) and Skill.Ready then
          begin
            FControl.UseSkill(SkillID);
            Sleep(500);
            Break;
          end;
        end;

        if FConfig.AutoAttack then
          FControl.Attack(1000);
      end
      else if (FWorld.Target <> nil) and FWorld.Target.Dead then
        FControl.CancelTarget;

      { Return to spot }
      if FConfig.ReturnToSpot and (FConfig.SpotX <> 0) then
      begin
        var Dist := FWorld.Me.DistTo(FConfig.SpotX, FConfig.SpotY, FConfig.SpotZ);
        if Dist > FConfig.SpotRange then
          FControl.MoveTo(FConfig.SpotX, FConfig.SpotY, FConfig.SpotZ);
      end;

      Sleep(500);
    except
      on E: Exception do
      begin
        Log('Bot loop error: ' + E.Message);
        Sleep(1000);
      end;
    end;
  end;
end;

procedure TL2BotEngine.HandleDeath;
begin
  Log('Character is dead, resurrecting...');
  Sleep(3000);
  FControl.GoHome;
  Sleep(10000);
end;

procedure TL2BotEngine.CheckPotions;
begin
  if (FWorld.Me.HPPercent < FConfig.HPPotionPercent) and (FConfig.HPPotionID > 0) then
    FControl.UseItem(FConfig.HPPotionID);
  if (FWorld.Me.MPPercent < FConfig.MPPotionPercent) and (FConfig.MPPotionID > 0) then
    FControl.UseItem(FConfig.MPPotionID);
end;

procedure TL2BotEngine.RegisterPacketHandlers;
begin
  if FGameClient = nil then Exit;
  FGameClient.RegisterHandler($32, OnUserInfo);
  FGameClient.RegisterHandler($31, OnCharInfo);
  FGameClient.RegisterHandler($0C, OnNpcInfo);
  FGameClient.RegisterHandler($18, OnStatusUpdate);
  FGameClient.RegisterHandler($2F, OnMoveToLocation);
  FGameClient.RegisterHandler($59, OnStopMove);
  FGameClient.RegisterHandler($00, OnDie);
  FGameClient.RegisterHandler($01, OnRevive);
  FGameClient.RegisterHandler($29, OnTargetSelected);
  FGameClient.RegisterHandler($2A, OnTargetUnselected);
  FGameClient.RegisterHandler($12, OnDeleteObject);
  FGameClient.RegisterHandler($27, OnItemList);
  FGameClient.RegisterHandler($5F, OnSkillList);
  FGameClient.RegisterHandler($4A, OnSay2);
  FGameClient.RegisterHandler($16, OnDropItem);
end;

{ ══════════════════════════════════════════════════════════════════
  Packet Handlers
  ══════════════════════════════════════════════════════════════════ }

procedure TL2BotEngine.OnUserInfo(Reader: TPacketReader);
begin
  FWorld.Me.X := Reader.ReadSignedDWord;
  FWorld.Me.Y := Reader.ReadSignedDWord;
  FWorld.Me.Z := Reader.ReadSignedDWord;
  FWorld.Me.Heading := Reader.ReadDWord;
  FWorld.Me.ObjectID := Reader.ReadDWord;
  FWorld.Me.Name := Reader.ReadString;
  FWorld.Me.Race := Reader.ReadDWord;
  FWorld.Me.Sex := Reader.ReadDWord;
  FWorld.Me.ClassID := Reader.ReadDWord;
  FWorld.Me.Level := Reader.ReadDWord;
  FWorld.Me.Exp := Reader.ReadQWord;
end;

procedure TL2BotEngine.OnCharInfo(Reader: TPacketReader);
var
  X, Y, Z: Integer;
  Heading: Integer;
  OID: Cardinal;
  CharName: string;
  Ch: TL2Char;
begin
  X := Reader.ReadSignedDWord;
  Y := Reader.ReadSignedDWord;
  Z := Reader.ReadSignedDWord;
  Heading := Reader.ReadDWord;
  OID := Reader.ReadDWord;
  CharName := Reader.ReadString;

  Ch := FWorld.Chars.Get(OID);
  if Ch = nil then
  begin
    Ch := TL2Char.Create;
    Ch.ObjectID := OID;
    FWorld.Chars.Add(OID, Ch);
  end;
  Ch.X := X;
  Ch.Y := Y;
  Ch.Z := Z;
  Ch.Heading := Heading;
  Ch.Name := CharName;
end;

procedure TL2BotEngine.OnNpcInfo(Reader: TPacketReader);
var
  OID: Cardinal;
  NpcID: Integer;
  Npc: TL2Npc;
begin
  OID := Reader.ReadDWord;
  NpcID := Reader.ReadDWord;

  Npc := FWorld.Npcs.Get(OID);
  if Npc = nil then
  begin
    Npc := TL2Npc.Create;
    Npc.ObjectID := OID;
    FWorld.Npcs.Add(OID, Npc);
  end;
  Npc.NpcID := NpcID;
  Npc.IsAttackable := Reader.ReadDWord = 1;
  Npc.X := Reader.ReadSignedDWord;
  Npc.Y := Reader.ReadSignedDWord;
  Npc.Z := Reader.ReadSignedDWord;
end;

procedure TL2BotEngine.OnStatusUpdate(Reader: TPacketReader);
var
  OID: Cardinal;
  Count, I: Integer;
  AttrID: Cardinal;
  AttrVal: Cardinal;
  Live: TL2Live;
begin
  OID := Reader.ReadDWord;
  Count := Reader.ReadDWord;
  Live := FWorld.FindLive(OID);
  if Live = nil then Exit;

  for I := 0 to Count - 1 do
  begin
    AttrID := Reader.ReadDWord;
    AttrVal := Reader.ReadDWord;
    case AttrID of
      $09: Live.CurHP := AttrVal;
      $0A: Live.MaxHP := AttrVal;
      $0B: Live.CurMP := AttrVal;
      $0C: Live.MaxMP := AttrVal;
      $21: if Live is TL2Char then TL2Char(Live).CurCP := AttrVal;
      $22: if Live is TL2Char then TL2Char(Live).MaxCP := AttrVal;
    end;
  end;
end;

procedure TL2BotEngine.OnMoveToLocation(Reader: TPacketReader);
var
  OID: Cardinal;
  SrcX, SrcY, SrcZ: Integer;
  Obj: TL2Object;
begin
  OID := Reader.ReadDWord;
  Reader.Skip(12); { dst x/y/z }
  SrcX := Reader.ReadSignedDWord;
  SrcY := Reader.ReadSignedDWord;
  SrcZ := Reader.ReadSignedDWord;
  Obj := FWorld.FindObject(OID);
  if (Obj <> nil) and (Obj is TL2Spawn) then
  begin
    TL2Spawn(Obj).X := SrcX;
    TL2Spawn(Obj).Y := SrcY;
    TL2Spawn(Obj).Z := SrcZ;
  end;
end;

procedure TL2BotEngine.OnStopMove(Reader: TPacketReader);
var
  OID: Cardinal;
  X, Y, Z: Integer;
  Obj: TL2Object;
begin
  OID := Reader.ReadDWord;
  X := Reader.ReadSignedDWord;
  Y := Reader.ReadSignedDWord;
  Z := Reader.ReadSignedDWord;
  Obj := FWorld.FindObject(OID);
  if (Obj <> nil) and (Obj is TL2Spawn) then
  begin
    TL2Spawn(Obj).X := X;
    TL2Spawn(Obj).Y := Y;
    TL2Spawn(Obj).Z := Z;
  end;
end;

procedure TL2BotEngine.OnDie(Reader: TPacketReader);
var
  OID: Cardinal;
  Live: TL2Live;
begin
  OID := Reader.ReadDWord;
  Live := FWorld.FindLive(OID);
  if Live <> nil then
  begin
    Live.IsDead := True;
    Live.CurHP := 0;
  end;
end;

procedure TL2BotEngine.OnRevive(Reader: TPacketReader);
var
  OID: Cardinal;
  Live: TL2Live;
begin
  OID := Reader.ReadDWord;
  Live := FWorld.FindLive(OID);
  if Live <> nil then
    Live.IsDead := False;
end;

procedure TL2BotEngine.OnTargetSelected(Reader: TPacketReader);
var
  OID, TargetOID: Cardinal;
begin
  OID := Reader.ReadDWord;
  TargetOID := Reader.ReadDWord;
  if OID = FWorld.Me.ObjectID then
    FWorld.Target := FWorld.FindLive(TargetOID);
end;

procedure TL2BotEngine.OnTargetUnselected(Reader: TPacketReader);
var
  OID: Cardinal;
begin
  OID := Reader.ReadDWord;
  if OID = FWorld.Me.ObjectID then
    FWorld.Target := nil;
end;

procedure TL2BotEngine.OnDeleteObject(Reader: TPacketReader);
begin
  FWorld.DeleteObject(Reader.ReadDWord);
end;

procedure TL2BotEngine.OnItemList(Reader: TPacketReader);
var
  Count, I: Integer;
  Item: TL2Item;
begin
  Count := Reader.ReadWord;
  FWorld.Inventory.Clear;

  for I := 0 to Count - 1 do
  begin
    Item := TL2Item.Create;
    Reader.Skip(2); { type }
    Item.ObjectID := Reader.ReadDWord;
    Item.ItemID := Reader.ReadDWord;
    Reader.Skip(4); { slot }
    Item.Count := Reader.ReadQWord;
    Reader.Skip(2); { item type 2 }
    Reader.Skip(2); { custom type 1 }
    Item.IsEquipped := Reader.ReadWord <> 0;
    Item.BodyPart := Reader.ReadDWord;
    Item.EnchantLevel := Reader.ReadWord;
    Reader.Skip(2); { custom type 2 }
    FWorld.Inventory.Add(Item.ObjectID, Item);
  end;
end;

procedure TL2BotEngine.OnSkillList(Reader: TPacketReader);
var
  Count, I: Integer;
  Skill: TL2Skill;
  Pair: TPair<Integer, TL2Skill>;
begin
  Count := Reader.ReadDWord;

  for Pair in FWorld.Skills do
    Pair.Value.Free;
  FWorld.Skills.Clear;

  for I := 0 to Count - 1 do
  begin
    Skill := TL2Skill.Create;
    Skill.IsPassive := Reader.ReadDWord = 1;
    Skill.Level := Reader.ReadDWord;
    Skill.SkillID := Reader.ReadDWord;
    Reader.Skip(1); { disabled }
    Reader.Skip(1); { enchantable }
    FWorld.Skills.AddOrSetValue(Skill.SkillID, Skill);
  end;
end;

procedure TL2BotEngine.OnSay2(Reader: TPacketReader);
var
  OID: Cardinal;
  ChatType: Integer;
  CharName, Msg: string;
begin
  OID := Reader.ReadDWord;
  ChatType := Reader.ReadDWord;
  CharName := Reader.ReadString;
  Msg := Reader.ReadString;
  Log(Format('[Chat:%d] %s: %s', [ChatType, CharName, Msg]));
end;

procedure TL2BotEngine.OnDropItem(Reader: TPacketReader);
var
  OID: Cardinal;
  ItemID, X, Y, Z, Count: Integer;
  Drop: TL2Drop;
begin
  OID := Reader.ReadDWord;
  ItemID := Reader.ReadDWord;
  X := Reader.ReadSignedDWord;
  Y := Reader.ReadSignedDWord;
  Z := Reader.ReadSignedDWord;
  Count := Reader.ReadDWord;

  Drop := TL2Drop.Create;
  Drop.ObjectID := OID;
  Drop.ItemID := ItemID;
  Drop.X := X;
  Drop.Y := Y;
  Drop.Z := Z;
  Drop.Count := Count;
  FWorld.Drops.Add(OID, Drop);
end;

end.
