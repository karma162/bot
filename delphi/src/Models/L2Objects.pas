{ L2Objects - Game World Object Hierarchy
  Mirrors the Adrenaline Bot API class structure:
  TL2Object -> TL2Spawn -> TL2Live -> TL2Char / TL2Npc
  Plus: TL2Item, TL2Skill, TL2Buff, TL2Drop, TL2Party }

unit L2Objects;

interface

uses
  System.SysUtils, System.Classes, System.Math,
  System.Generics.Collections;

type
  TL2Race = (lrHuman = 0, lrElf = 1, lrDarkElf = 2,
    lrOrc = 3, lrDwarf = 4, lrKamael = 5);

  TChatType = (ctAll = 0, ctShout = 1, ctTell = 2,
    ctParty = 3, ctClan = 4, ctGM = 5, ctPetition = 6,
    ctPetitionPlayer = 7, ctTrade = 8, ctAlliance = 9,
    ctAnnounce = 10, ctHero = 17);

  TRestartType = (rtVillage = 0, rtClanHall = 1, rtCastle = 2,
    rtSiege = 3, rtFixed = 4);

  { Base game object }
  TL2Object = class
  public
    ObjectID: Cardinal;
    Name: string;
    constructor Create; virtual;
  end;

  { Object with position }
  TL2Spawn = class(TL2Object)
  public
    X, Y, Z: Integer;
    Heading: Integer;
    function DistTo(AX, AY, AZ: Integer): Double; overload;
    function DistTo(AObj: TL2Spawn): Double; overload;
    function InRange(AX, AY, AZ: Integer; ARange: Integer;
      AZLimit: Integer = 1000): Boolean;
    constructor Create; override;
  end;

  TL2Buff = class
  public
    SkillID: Integer;
    Name: string;
    Level: Integer;
    Duration: Integer;
    constructor Create; overload;
    constructor Create(ASkillID, ALevel, ADuration: Integer;
      const AName: string = ''); overload;
  end;

  { Living object with HP/MP }
  TL2Live = class(TL2Spawn)
  public
    CurHP: Double;
    MaxHP: Double;
    CurMP: Double;
    MaxMP: Double;
    Level: Integer;
    IsDead: Boolean;
    IsAttackable: Boolean;
    Buffs: TObjectList<TL2Buff>;

    constructor Create; override;
    destructor Destroy; override;

    function HPPercent: Integer;
    function MPPercent: Integer;
    function Dead: Boolean;
    function HasBuff(SkillID: Integer): Boolean;
    function GetBuff(SkillID: Integer): TL2Buff;
    function BuffCount: Integer;
  end;

  { Player character }
  TL2Char = class(TL2Live)
  public
    Race: Integer;
    Sex: Integer;
    ClassID: Integer;
    CurCP: Double;
    MaxCP: Double;
    ClanID: Cardinal;
    ClanName: string;
    AllyID: Cardinal;
    AllyName: string;
    Title: string;
    IsPremium: Boolean;
    Exp: UInt64;
    SP: Cardinal;

    constructor Create; override;
    function CPPercent: Integer;
  end;

  { NPC / Monster }
  TL2Npc = class(TL2Live)
  public
    NpcID: Integer;
    IsPet: Boolean;
    OwnerOID: Cardinal;
    constructor Create; override;
  end;

  { Inventory item }
  TL2Item = class(TL2Object)
  public
    ItemID: Integer;
    Count: Int64;
    EnchantLevel: Integer;
    IsEquipped: Boolean;
    BodyPart: Integer;
    Grade: Integer;
    constructor Create; override;
    function ID: Integer;
    function Enchant: Integer;
    function Equipped: Boolean;
  end;

  { Character skill }
  TL2Skill = class
  public
    SkillID: Integer;
    Name: string;
    Level: Integer;
    IsPassive: Boolean;
    IsDisabled: Boolean;
    ReuseDelay: Integer;
    LastUsed: TDateTime;
    Range: Integer;
    constructor Create;
    function OnCooldown: Boolean;
    function Ready: Boolean;
  end;

  { Item on ground }
  TL2Drop = class(TL2Spawn)
  public
    ItemID: Integer;
    Count: Integer;
    OwnerOID: Cardinal;
    constructor Create; override;
  end;

  { Static world object (doors, signs) }
  TL2StaticObject = class(TL2Spawn)
  public
    StaticID: Integer;
    MeshIndex: Integer;
    IsOpen: Boolean;
    constructor Create; override;
  end;

  { Party member }
  TL2PartyMember = class
  public
    ObjectID: Cardinal;
    Name: string;
    CurHP: Double;
    MaxHP: Double;
    CurMP: Double;
    MaxMP: Double;
    Level: Integer;
    ClassID: Integer;
  end;

  { Party }
  TL2Party = class
  public
    LeaderOID: Cardinal;
    Members: TObjectList<TL2PartyMember>;
    LootType: Integer;
    constructor Create;
    destructor Destroy; override;
    function Size: Integer;
    function GetLeader: TL2PartyMember;
    function GetMember(const AName: string): TL2PartyMember;
  end;

implementation

{ TL2Object }

constructor TL2Object.Create;
begin
  inherited;
  ObjectID := 0;
  Name := '';
end;

{ TL2Spawn }

constructor TL2Spawn.Create;
begin
  inherited;
  X := 0; Y := 0; Z := 0;
  Heading := 0;
end;

function TL2Spawn.DistTo(AX, AY, AZ: Integer): Double;
begin
  Result := Sqrt(Sqr(Double(X - AX)) + Sqr(Double(Y - AY)) + Sqr(Double(Z - AZ)));
end;

function TL2Spawn.DistTo(AObj: TL2Spawn): Double;
begin
  Result := DistTo(AObj.X, AObj.Y, AObj.Z);
end;

function TL2Spawn.InRange(AX, AY, AZ, ARange, AZLimit: Integer): Boolean;
begin
  if Abs(Z - AZ) > AZLimit then
    Exit(False);
  Result := DistTo(AX, AY, AZ) <= ARange;
end;

{ TL2Buff }

constructor TL2Buff.Create;
begin
  inherited;
  SkillID := 0;
  Level := 0;
  Duration := 0;
end;

constructor TL2Buff.Create(ASkillID, ALevel, ADuration: Integer;
  const AName: string);
begin
  inherited Create;
  SkillID := ASkillID;
  Name := AName;
  Level := ALevel;
  Duration := ADuration;
end;

{ TL2Live }

constructor TL2Live.Create;
begin
  inherited;
  CurHP := 0; MaxHP := 0;
  CurMP := 0; MaxMP := 0;
  Level := 0;
  IsDead := False;
  IsAttackable := False;
  Buffs := TObjectList<TL2Buff>.Create(True);
end;

destructor TL2Live.Destroy;
begin
  Buffs.Free;
  inherited;
end;

function TL2Live.HPPercent: Integer;
begin
  if MaxHP <= 0 then Exit(0);
  Result := Round((CurHP / MaxHP) * 100);
end;

function TL2Live.MPPercent: Integer;
begin
  if MaxMP <= 0 then Exit(0);
  Result := Round((CurMP / MaxMP) * 100);
end;

function TL2Live.Dead: Boolean;
begin
  Result := IsDead or (CurHP <= 0);
end;

function TL2Live.HasBuff(SkillID: Integer): Boolean;
var
  Buff: TL2Buff;
begin
  for Buff in Buffs do
    if Buff.SkillID = SkillID then
      Exit(True);
  Result := False;
end;

function TL2Live.GetBuff(SkillID: Integer): TL2Buff;
var
  Buff: TL2Buff;
begin
  for Buff in Buffs do
    if Buff.SkillID = SkillID then
      Exit(Buff);
  Result := nil;
end;

function TL2Live.BuffCount: Integer;
begin
  Result := Buffs.Count;
end;

{ TL2Char }

constructor TL2Char.Create;
begin
  inherited;
  Race := 0; Sex := 0; ClassID := 0;
  CurCP := 0; MaxCP := 0;
  ClanID := 0; AllyID := 0;
  Exp := 0; SP := 0;
  IsPremium := False;
end;

function TL2Char.CPPercent: Integer;
begin
  if MaxCP <= 0 then Exit(0);
  Result := Round((CurCP / MaxCP) * 100);
end;

{ TL2Npc }

constructor TL2Npc.Create;
begin
  inherited;
  NpcID := 0;
  IsPet := False;
  OwnerOID := 0;
end;

{ TL2Item }

constructor TL2Item.Create;
begin
  inherited;
  ItemID := 0; Count := 0;
  EnchantLevel := 0;
  IsEquipped := False;
  BodyPart := 0; Grade := 0;
end;

function TL2Item.ID: Integer;
begin
  Result := ItemID;
end;

function TL2Item.Enchant: Integer;
begin
  Result := EnchantLevel;
end;

function TL2Item.Equipped: Boolean;
begin
  Result := IsEquipped;
end;

{ TL2Skill }

constructor TL2Skill.Create;
begin
  inherited;
  SkillID := 0; Level := 0;
  IsPassive := False; IsDisabled := False;
  ReuseDelay := 0; LastUsed := 0;
  Range := 0;
end;

function TL2Skill.OnCooldown: Boolean;
begin
  if ReuseDelay <= 0 then Exit(False);
  if LastUsed = 0 then Exit(False);
  Result := (Now - LastUsed) * 86400000 < ReuseDelay;
end;

function TL2Skill.Ready: Boolean;
begin
  Result := (not IsPassive) and (not IsDisabled) and (not OnCooldown);
end;

{ TL2Drop }

constructor TL2Drop.Create;
begin
  inherited;
  ItemID := 0; Count := 0;
  OwnerOID := 0;
end;

{ TL2StaticObject }

constructor TL2StaticObject.Create;
begin
  inherited;
  StaticID := 0; MeshIndex := 0;
  IsOpen := False;
end;

{ TL2Party }

constructor TL2Party.Create;
begin
  inherited;
  LeaderOID := 0;
  Members := TObjectList<TL2PartyMember>.Create(True);
  LootType := 0;
end;

destructor TL2Party.Destroy;
begin
  Members.Free;
  inherited;
end;

function TL2Party.Size: Integer;
begin
  Result := Members.Count;
end;

function TL2Party.GetLeader: TL2PartyMember;
var
  M: TL2PartyMember;
begin
  for M in Members do
    if M.ObjectID = LeaderOID then
      Exit(M);
  Result := nil;
end;

function TL2Party.GetMember(const AName: string): TL2PartyMember;
var
  M: TL2PartyMember;
begin
  for M in Members do
    if SameText(M.Name, AName) then
      Exit(M);
  Result := nil;
end;

end.
