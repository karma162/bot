{ L2Control - High-Level Bot Automation API
  Equivalent to Adrenaline Bot's TL2Control class.
  Provides methods for movement, combat, targeting, items, skills, social. }

unit L2Control;

interface

uses
  System.SysUtils, System.Classes, System.Math,
  L2Objects, L2World, L2GameClient, L2Packet;

type
  TL2Control = class
  private
    FWorld: TGameWorld;
    FClient: TL2GameClient;
  public
    constructor Create(AWorld: TGameWorld; AClient: TL2GameClient);

    { Movement }
    procedure MoveTo(X, Y, Z: Integer; Timeout: Integer = 8000);
    procedure MoveToObj(Obj: TL2Spawn; Delta: Integer = 0);
    procedure DMoveTo(X, Y, Z: Integer);
    procedure MoveToTarget(Delta: Integer = -100);
    procedure Unstuck;
    procedure GoHome(ResType: TRestartType = rtVillage);

    { Combat }
    procedure Attack(PauseTime: Integer = 2000; Force: Boolean = False);
    function Pickup(RangeVal: Integer = 250; ZLimit: Integer = 150): Integer;
    procedure Stand;
    procedure Sit;

    { Targeting }
    procedure SetTarget(ObjID: Cardinal); overload;
    procedure SetTarget(const Name: string); overload;
    procedure SetTarget(Obj: TL2Live); overload;
    procedure CancelTarget;
    function AutoTarget(RangeVal: Integer = 2000;
      ZLimit: Integer = 300): Boolean;
    function FindEnemy: TL2Npc;
    procedure Assist(const Name: string);
    procedure IgnoreObj(Obj: TL2Object);
    procedure ClearIgnore;

    { Skills }
    procedure UseSkill(SkillID: Integer; Force: Boolean = False;
      Shift: Boolean = False); overload;
    procedure UseSkill(const SkillName: string; Force: Boolean = False;
      Shift: Boolean = False); overload;
    procedure StopCasting;
    procedure Dispel(SkillID: Integer);

    { Items }
    procedure UseItem(ItemID: Integer; Force: Boolean = False); overload;
    procedure UseItem(const ItemName: string; Force: Boolean = False); overload;
    procedure UseItem(Item: TL2Item; Force: Boolean = False); overload;
    procedure AutoSoulshot(ItemID: Integer = 0);

    { NPC Interaction }
    procedure NpcDialog(Obj: TL2Npc);
    procedure NpcExchange;

    { Social }
    procedure Say(const Text: string; ChatType: TChatType = ctAll);
    procedure PartyInvite(const Name: string);
    procedure PartyLeave;

    { Utility }
    procedure Delay(Ms: Integer);

    property World: TGameWorld read FWorld;
    property Client: TL2GameClient read FClient;
  end;

implementation

uses
  Winapi.Windows;

constructor TL2Control.Create(AWorld: TGameWorld; AClient: TL2GameClient);
begin
  inherited Create;
  FWorld := AWorld;
  FClient := AClient;
end;

{ ══════════════════════════════════════════════════════════════════
  Movement
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.MoveTo(X, Y, Z, Timeout: Integer);
var
  StartTime: Cardinal;
begin
  FClient.SendMoveTo(X, Y, Z);
  StartTime := GetTickCount;
  while (GetTickCount - StartTime) < Cardinal(Timeout) do
  begin
    if FWorld.Me.DistTo(X, Y, Z) < 50 then
      Break;
    Sleep(100);
  end;
end;

procedure TL2Control.MoveToObj(Obj: TL2Spawn; Delta: Integer);
var
  DX, DY: Double;
  Dist: Double;
  TX, TY, TZ: Integer;
begin
  if Obj = nil then Exit;

  if Delta > 0 then
  begin
    Dist := FWorld.Me.DistTo(Obj);
    if Dist > 0 then
    begin
      DX := (Obj.X - FWorld.Me.X) / Dist;
      DY := (Obj.Y - FWorld.Me.Y) / Dist;
      TX := Obj.X - Round(DX * Delta);
      TY := Obj.Y - Round(DY * Delta);
      TZ := Obj.Z;
      FClient.SendMoveTo(TX, TY, TZ);
    end;
  end
  else
    FClient.SendMoveTo(Obj.X, Obj.Y, Obj.Z);
end;

procedure TL2Control.DMoveTo(X, Y, Z: Integer);
begin
  FClient.SendMoveTo(X, Y, Z);
end;

procedure TL2Control.MoveToTarget(Delta: Integer);
begin
  if FWorld.Target <> nil then
    MoveToObj(FWorld.Target, Abs(Delta));
end;

procedure TL2Control.Unstuck;
begin
  FClient.SendBypass('_unstuck');
end;

procedure TL2Control.GoHome(ResType: TRestartType);
begin
  FClient.SendRequestRestart;
end;

{ ══════════════════════════════════════════════════════════════════
  Combat
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.Attack(PauseTime: Integer; Force: Boolean);
var
  Target: TL2Live;
begin
  Target := FWorld.Target;
  if Target = nil then Exit;
  if Target.Dead then Exit;

  FClient.SendAttack(Target.ObjectID, Target.X, Target.Y, Target.Z);
  if PauseTime > 0 then
    Sleep(PauseTime);
end;

function TL2Control.Pickup(RangeVal, ZLimit: Integer): Integer;
var
  Drop: TL2Drop;
  Count: Integer;
begin
  Count := 0;
  repeat
    Drop := FWorld.GetNearestDrop(RangeVal, ZLimit);
    if Drop = nil then
      Break;
    FClient.SendPickUp(Drop.ObjectID);
    Sleep(200);
    Inc(Count);
  until Drop = nil;
  Result := Count;
end;

procedure TL2Control.Stand;
begin
  FClient.SendAction(FWorld.Me.ObjectID, FWorld.Me.X, FWorld.Me.Y, FWorld.Me.Z, 0);
end;

procedure TL2Control.Sit;
begin
  FClient.SendAction(FWorld.Me.ObjectID, FWorld.Me.X, FWorld.Me.Y, FWorld.Me.Z, 0);
end;

{ ══════════════════════════════════════════════════════════════════
  Targeting
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.SetTarget(ObjID: Cardinal);
var
  Live: TL2Live;
begin
  Live := FWorld.FindLive(ObjID);
  if Live <> nil then
  begin
    FClient.SendAction(ObjID, Live.X, Live.Y, Live.Z, 0);
    FWorld.Target := Live;
  end;
end;

procedure TL2Control.SetTarget(const Name: string);
var
  Npc: TL2Npc;
  Ch: TL2Char;
begin
  Npc := FWorld.Npcs.FindByName(Name);
  if Npc <> nil then
  begin
    SetTarget(Npc.ObjectID);
    Exit;
  end;
  Ch := FWorld.Chars.FindByName(Name);
  if Ch <> nil then
    SetTarget(Ch.ObjectID);
end;

procedure TL2Control.SetTarget(Obj: TL2Live);
begin
  if Obj <> nil then
    SetTarget(Obj.ObjectID);
end;

procedure TL2Control.CancelTarget;
begin
  FClient.SendCancelTarget;
  FWorld.Target := nil;
end;

function TL2Control.AutoTarget(RangeVal, ZLimit: Integer): Boolean;
var
  Npc: TL2Npc;
begin
  Npc := FWorld.GetNearestNpc(RangeVal, ZLimit);
  if Npc <> nil then
  begin
    SetTarget(Npc);
    Result := True;
  end
  else
    Result := False;
end;

function TL2Control.FindEnemy: TL2Npc;
begin
  Result := FWorld.GetNearestNpc(2000, 300, True);
end;

procedure TL2Control.Assist(const Name: string);
begin
  FClient.SendBypass(Format('_assist %s', [Name]));
end;

procedure TL2Control.IgnoreObj(Obj: TL2Object);
begin
  if Obj <> nil then
    FWorld.Ignore(Obj.ObjectID);
end;

procedure TL2Control.ClearIgnore;
begin
  FWorld.ClearIgnore;
end;

{ ══════════════════════════════════════════════════════════════════
  Skills
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.UseSkill(SkillID: Integer; Force, Shift: Boolean);
var
  Skill: TL2Skill;
begin
  if not Force then
  begin
    Skill := FWorld.GetSkillByID(SkillID);
    if (Skill <> nil) and (not Skill.Ready) then
      Exit;
  end;
  FClient.SendUseSkill(SkillID, Force, Shift);
end;

procedure TL2Control.UseSkill(const SkillName: string; Force, Shift: Boolean);
var
  Skill: TL2Skill;
begin
  Skill := FWorld.GetSkillByName(SkillName);
  if Skill <> nil then
    UseSkill(Skill.SkillID, Force, Shift);
end;

procedure TL2Control.StopCasting;
begin
  FClient.SendBypass('_stop_casting');
end;

procedure TL2Control.Dispel(SkillID: Integer);
begin
  FClient.SendBypass(Format('_dispel %d', [SkillID]));
end;

{ ══════════════════════════════════════════════════════════════════
  Items
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.UseItem(ItemID: Integer; Force: Boolean);
var
  Item: TL2Item;
begin
  Item := FWorld.GetItemByID(ItemID);
  if Item <> nil then
    FClient.SendUseItem(Item.ObjectID, Force);
end;

procedure TL2Control.UseItem(const ItemName: string; Force: Boolean);
var
  Item: TL2Item;
begin
  Item := FWorld.GetItemByName(ItemName);
  if Item <> nil then
    FClient.SendUseItem(Item.ObjectID, Force);
end;

procedure TL2Control.UseItem(Item: TL2Item; Force: Boolean);
begin
  if Item <> nil then
    FClient.SendUseItem(Item.ObjectID, Force);
end;

procedure TL2Control.AutoSoulshot(ItemID: Integer);
begin
  if ItemID > 0 then
    FClient.SendBypass(Format('_auto_soulshot %d', [ItemID]));
end;

{ ══════════════════════════════════════════════════════════════════
  NPC Interaction
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.NpcDialog(Obj: TL2Npc);
begin
  if Obj <> nil then
    FClient.SendAction(Obj.ObjectID, Obj.X, Obj.Y, Obj.Z, 0);
end;

procedure TL2Control.NpcExchange;
begin
  FClient.SendBypass('_npc_exchange');
end;

{ ══════════════════════════════════════════════════════════════════
  Social
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.Say(const Text: string; ChatType: TChatType);
begin
  FClient.SendSay(Text, Ord(ChatType));
end;

procedure TL2Control.PartyInvite(const Name: string);
begin
  FClient.SendBypass(Format('_party_invite %s', [Name]));
end;

procedure TL2Control.PartyLeave;
begin
  FClient.SendBypass('_party_leave');
end;

{ ══════════════════════════════════════════════════════════════════
  Utility
  ══════════════════════════════════════════════════════════════════ }

procedure TL2Control.Delay(Ms: Integer);
begin
  Sleep(Ms);
end;

end.
