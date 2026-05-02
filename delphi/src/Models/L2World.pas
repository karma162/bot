{ L2World - Game World State Manager
  Maintains all visible objects: characters, NPCs, drops, items, skills.
  Thread-safe access via critical sections. }

unit L2World;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Math,
  System.Generics.Collections, L2Objects;

type
  { Thread-safe object list }
  TObjectList<T: TL2Object> = class
  private
    FItems: TDictionary<Cardinal, T>;
    FLock: TCriticalSection;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(ObjID: Cardinal; Obj: T);
    function Get(ObjID: Cardinal): T;
    procedure Remove(ObjID: Cardinal);
    procedure Clear;
    function Count: Integer;
    function FindByName(const AName: string): T;
    function ToArray: TArray<T>;
    procedure ForEach(Proc: TProc<T>);
  end;

  TGameWorld = class
  private
    FMe: TL2Char;
    FTarget: TL2Live;
    FIgnoreList: TList<Cardinal>;
  public
    Chars: TObjectList<TL2Char>;
    Npcs: TObjectList<TL2Npc>;
    Drops: TObjectList<TL2Drop>;
    StaticObjects: TObjectList<TL2StaticObject>;
    Inventory: TObjectList<TL2Item>;
    Skills: TDictionary<Integer, TL2Skill>;
    Party: TL2Party;

    constructor Create;
    destructor Destroy; override;

    property Me: TL2Char read FMe;
    property Target: TL2Live read FTarget write FTarget;

    function FindObject(ObjID: Cardinal): TL2Object;
    function FindLive(ObjID: Cardinal): TL2Live;
    procedure DeleteObject(ObjID: Cardinal);

    function GetNearestNpc(RangeVal: Integer = 2000; ZLimit: Integer = 300;
      AttackableOnly: Boolean = True): TL2Npc;
    function GetNearestDrop(RangeVal: Integer = 250;
      ZLimit: Integer = 150): TL2Drop;
    function GetNearestPlayer(RangeVal: Integer = 2000): TL2Char;

    function GetSkillByID(SkillID: Integer): TL2Skill;
    function GetSkillByName(const AName: string): TL2Skill;
    function GetItemByID(ItemID: Integer): TL2Item;
    function GetItemByName(const AName: string): TL2Item;

    procedure Ignore(ObjID: Cardinal);
    procedure ClearIgnore;
    function IsIgnored(ObjID: Cardinal): Boolean;

    procedure Reset;
  end;

implementation

{ TObjectList<T> }

constructor TObjectList<T>.Create;
begin
  inherited Create;
  FItems := TDictionary<Cardinal, T>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TObjectList<T>.Destroy;
begin
  Clear;
  FItems.Free;
  FLock.Free;
  inherited;
end;

procedure TObjectList<T>.Add(ObjID: Cardinal; Obj: T);
begin
  FLock.Enter;
  try
    if FItems.ContainsKey(ObjID) then
      FItems[ObjID].Free;
    FItems.AddOrSetValue(ObjID, Obj);
  finally
    FLock.Leave;
  end;
end;

function TObjectList<T>.Get(ObjID: Cardinal): T;
begin
  FLock.Enter;
  try
    if not FItems.TryGetValue(ObjID, Result) then
      Result := nil;
  finally
    FLock.Leave;
  end;
end;

procedure TObjectList<T>.Remove(ObjID: Cardinal);
var
  Obj: T;
begin
  FLock.Enter;
  try
    if FItems.TryGetValue(ObjID, Obj) then
    begin
      FItems.Remove(ObjID);
      Obj.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TObjectList<T>.Clear;
var
  Pair: TPair<Cardinal, T>;
begin
  FLock.Enter;
  try
    for Pair in FItems do
      Pair.Value.Free;
    FItems.Clear;
  finally
    FLock.Leave;
  end;
end;

function TObjectList<T>.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FItems.Count;
  finally
    FLock.Leave;
  end;
end;

function TObjectList<T>.FindByName(const AName: string): T;
var
  Pair: TPair<Cardinal, T>;
begin
  FLock.Enter;
  try
    for Pair in FItems do
      if SameText(Pair.Value.Name, AName) then
        Exit(Pair.Value);
    Result := nil;
  finally
    FLock.Leave;
  end;
end;

function TObjectList<T>.ToArray: TArray<T>;
begin
  FLock.Enter;
  try
    Result := FItems.Values.ToArray;
  finally
    FLock.Leave;
  end;
end;

procedure TObjectList<T>.ForEach(Proc: TProc<T>);
var
  Pair: TPair<Cardinal, T>;
begin
  FLock.Enter;
  try
    for Pair in FItems do
      Proc(Pair.Value);
  finally
    FLock.Leave;
  end;
end;

{ TGameWorld }

constructor TGameWorld.Create;
begin
  inherited;
  FMe := TL2Char.Create;
  FTarget := nil;
  FIgnoreList := TList<Cardinal>.Create;
  Chars := TObjectList<TL2Char>.Create;
  Npcs := TObjectList<TL2Npc>.Create;
  Drops := TObjectList<TL2Drop>.Create;
  StaticObjects := TObjectList<TL2StaticObject>.Create;
  Inventory := TObjectList<TL2Item>.Create;
  Skills := TDictionary<Integer, TL2Skill>.Create;
  Party := TL2Party.Create;
end;

destructor TGameWorld.Destroy;
var
  Pair: TPair<Integer, TL2Skill>;
begin
  FMe.Free;
  Chars.Free;
  Npcs.Free;
  Drops.Free;
  StaticObjects.Free;
  Inventory.Free;
  for Pair in Skills do
    Pair.Value.Free;
  Skills.Free;
  Party.Free;
  FIgnoreList.Free;
  inherited;
end;

function TGameWorld.FindObject(ObjID: Cardinal): TL2Object;
begin
  if ObjID = FMe.ObjectID then
    Exit(FMe);
  Result := Chars.Get(ObjID);
  if Result <> nil then Exit;
  Result := Npcs.Get(ObjID);
  if Result <> nil then Exit;
  Result := Drops.Get(ObjID);
  if Result <> nil then Exit;
  Result := StaticObjects.Get(ObjID);
end;

function TGameWorld.FindLive(ObjID: Cardinal): TL2Live;
var
  Obj: TL2Object;
begin
  if ObjID = FMe.ObjectID then
    Exit(FMe);
  Obj := Chars.Get(ObjID);
  if Obj <> nil then Exit(TL2Live(Obj));
  Obj := Npcs.Get(ObjID);
  if Obj <> nil then Exit(TL2Live(Obj));
  Result := nil;
end;

procedure TGameWorld.DeleteObject(ObjID: Cardinal);
begin
  Chars.Remove(ObjID);
  Npcs.Remove(ObjID);
  Drops.Remove(ObjID);
  StaticObjects.Remove(ObjID);
end;

function TGameWorld.GetNearestNpc(RangeVal, ZLimit: Integer;
  AttackableOnly: Boolean): TL2Npc;
var
  NpcArr: TArray<TL2Npc>;
  Npc: TL2Npc;
  BestDist, Dist: Double;
begin
  Result := nil;
  BestDist := MaxDouble;
  NpcArr := Npcs.ToArray;

  for Npc in NpcArr do
  begin
    if Npc.Dead then Continue;
    if IsIgnored(Npc.ObjectID) then Continue;
    if AttackableOnly and (not Npc.IsAttackable) then Continue;
    if Abs(FMe.Z - Npc.Z) > ZLimit then Continue;

    Dist := FMe.DistTo(Npc);
    if (Dist <= RangeVal) and (Dist < BestDist) then
    begin
      BestDist := Dist;
      Result := Npc;
    end;
  end;
end;

function TGameWorld.GetNearestDrop(RangeVal, ZLimit: Integer): TL2Drop;
var
  DropArr: TArray<TL2Drop>;
  Drop: TL2Drop;
  BestDist, Dist: Double;
begin
  Result := nil;
  BestDist := MaxDouble;
  DropArr := Drops.ToArray;

  for Drop in DropArr do
  begin
    if IsIgnored(Drop.ObjectID) then Continue;
    if Abs(FMe.Z - Drop.Z) > ZLimit then Continue;

    Dist := FMe.DistTo(Drop);
    if (Dist <= RangeVal) and (Dist < BestDist) then
    begin
      BestDist := Dist;
      Result := Drop;
    end;
  end;
end;

function TGameWorld.GetNearestPlayer(RangeVal: Integer): TL2Char;
var
  CharArr: TArray<TL2Char>;
  Ch: TL2Char;
  BestDist, Dist: Double;
begin
  Result := nil;
  BestDist := MaxDouble;
  CharArr := Chars.ToArray;

  for Ch in CharArr do
  begin
    if Ch.Dead then Continue;
    Dist := FMe.DistTo(Ch);
    if (Dist <= RangeVal) and (Dist < BestDist) then
    begin
      BestDist := Dist;
      Result := Ch;
    end;
  end;
end;

function TGameWorld.GetSkillByID(SkillID: Integer): TL2Skill;
begin
  if not Skills.TryGetValue(SkillID, Result) then
    Result := nil;
end;

function TGameWorld.GetSkillByName(const AName: string): TL2Skill;
var
  Pair: TPair<Integer, TL2Skill>;
begin
  for Pair in Skills do
    if SameText(Pair.Value.Name, AName) then
      Exit(Pair.Value);
  Result := nil;
end;

function TGameWorld.GetItemByID(ItemID: Integer): TL2Item;
var
  Items: TArray<TL2Item>;
  Item: TL2Item;
begin
  Items := Inventory.ToArray;
  for Item in Items do
    if Item.ItemID = ItemID then
      Exit(Item);
  Result := nil;
end;

function TGameWorld.GetItemByName(const AName: string): TL2Item;
begin
  Result := Inventory.FindByName(AName);
end;

procedure TGameWorld.Ignore(ObjID: Cardinal);
begin
  if not FIgnoreList.Contains(ObjID) then
    FIgnoreList.Add(ObjID);
end;

procedure TGameWorld.ClearIgnore;
begin
  FIgnoreList.Clear;
end;

function TGameWorld.IsIgnored(ObjID: Cardinal): Boolean;
begin
  Result := FIgnoreList.Contains(ObjID);
end;

procedure TGameWorld.Reset;
begin
  FMe.Name := '';
  FMe.ObjectID := 0;
  FMe.CurHP := 0; FMe.MaxHP := 0;
  FMe.CurMP := 0; FMe.MaxMP := 0;
  FMe.CurCP := 0; FMe.MaxCP := 0;
  FMe.Level := 0;
  FMe.X := 0; FMe.Y := 0; FMe.Z := 0;
  FTarget := nil;
  Chars.Clear;
  Npcs.Clear;
  Drops.Clear;
  StaticObjects.Clear;
  Inventory.Clear;
  Skills.Clear;
  Party.Members.Clear;
  FIgnoreList.Clear;
end;

end.
