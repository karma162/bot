{ L2Script - Pascal Scripting Engine
  Provides a sandboxed Pascal script execution environment.
  Scripts have access to Bot (TL2Control), World, Me, Target, etc.
  Equivalent to Adrenaline Bot's PaxEngine scripting. }

unit L2Script;

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections,
  L2Objects, L2World, L2Control, L2Engine;

type
  TScriptState = (ssIdle, ssRunning, ssPaused, ssStopped, ssError);

  TScriptInfo = record
    Name: string;
    FileName: string;
    State: TScriptState;
    Error: string;
    StartTime: TDateTime;
  end;

  TScriptOutput = procedure(const Line: string) of object;

  { Script execution context }
  TScriptContext = class
  public
    Bot: TL2Control;
    World: TGameWorld;
    Engine: TL2BotEngine;
    function Me: TL2Char;
    function Target: TL2Live;
    function CharList: TArray<TL2Char>;
    function NpcList: TArray<TL2Npc>;
    function DropList: TArray<TL2Drop>;
    function Inventory: TArray<TL2Item>;
    function Party: TL2Party;
  end;

  { Script execution engine }
  TScriptEngine = class
  private
    FContext: TScriptContext;
    FScripts: TDictionary<string, TScriptInfo>;
    FState: TScriptState;
    FScriptThread: TThread;
    FOutput: TStringList;
    FOnOutput: TScriptOutput;
    FCurrentScript: string;

    procedure AddOutput(const Line: string);
  public
    constructor Create(AEngine: TL2BotEngine);
    destructor Destroy; override;

    procedure LoadScript(const FileName: string);
    procedure RunScript(const ScriptName: string);
    procedure StopScript;
    procedure PauseScript;
    procedure ResumeScript;

    function ListScripts(const Directory: string): TArray<string>;
    function GetScriptInfo: TScriptInfo;
    function GetOutput: TStringList;
    procedure ClearOutput;

    procedure Print(const Msg: string);
    procedure Delay(Ms: Integer);

    property Context: TScriptContext read FContext;
    property State: TScriptState read FState;
    property OnOutput: TScriptOutput read FOnOutput write FOnOutput;
    property CurrentScript: string read FCurrentScript;
  end;

  { Built-in script procedures available to scripts }
  TScriptAPI = class
  public
    class procedure RegisterAPI(AEngine: TScriptEngine);
  end;

implementation

uses
  System.IOUtils;

{ TScriptContext }

function TScriptContext.Me: TL2Char;
begin
  Result := World.Me;
end;

function TScriptContext.Target: TL2Live;
begin
  Result := World.Target;
end;

function TScriptContext.CharList: TArray<TL2Char>;
begin
  Result := World.Chars.ToArray;
end;

function TScriptContext.NpcList: TArray<TL2Npc>;
begin
  Result := World.Npcs.ToArray;
end;

function TScriptContext.DropList: TArray<TL2Drop>;
begin
  Result := World.Drops.ToArray;
end;

function TScriptContext.Inventory: TArray<TL2Item>;
begin
  Result := World.Inventory.ToArray;
end;

function TScriptContext.Party: TL2Party;
begin
  Result := World.Party;
end;

{ TScriptEngine }

constructor TScriptEngine.Create(AEngine: TL2BotEngine);
begin
  inherited Create;
  FContext := TScriptContext.Create;
  FContext.Bot := AEngine.Control;
  FContext.World := AEngine.World;
  FContext.Engine := AEngine;
  FScripts := TDictionary<string, TScriptInfo>.Create;
  FOutput := TStringList.Create;
  FState := ssIdle;
end;

destructor TScriptEngine.Destroy;
begin
  StopScript;
  FContext.Free;
  FScripts.Free;
  FOutput.Free;
  inherited;
end;

procedure TScriptEngine.AddOutput(const Line: string);
begin
  FOutput.Add(FormatDateTime('hh:nn:ss', Now) + ' ' + Line);
  if Assigned(FOnOutput) then
    FOnOutput(Line);
end;

procedure TScriptEngine.LoadScript(const FileName: string);
var
  Info: TScriptInfo;
begin
  Info.Name := TPath.GetFileNameWithoutExtension(FileName);
  Info.FileName := FileName;
  Info.State := ssIdle;
  Info.Error := '';
  Info.StartTime := 0;
  FScripts.AddOrSetValue(Info.Name, Info);
end;

procedure TScriptEngine.RunScript(const ScriptName: string);
var
  Info: TScriptInfo;
  Source: string;
begin
  if FState = ssRunning then
    StopScript;

  if not FScripts.TryGetValue(ScriptName, Info) then
  begin
    AddOutput('Script not found: ' + ScriptName);
    Exit;
  end;

  if not FileExists(Info.FileName) then
  begin
    AddOutput('Script file not found: ' + Info.FileName);
    Exit;
  end;

  FCurrentScript := ScriptName;
  Info.StartTime := Now;
  Info.State := ssRunning;
  FScripts[ScriptName] := Info;
  FState := ssRunning;

  Source := TFile.ReadAllText(Info.FileName);
  AddOutput('Running script: ' + ScriptName);

  { Execute in separate thread }
  FScriptThread := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        { Script execution would use embedded Pascal interpreter here.
          For now, this serves as the framework structure.
          In production, integrate PaxCompiler or DWScript. }
        AddOutput('Script execution framework ready');
        AddOutput('Script completed: ' + ScriptName);
        FState := ssStopped;
      except
        on E: Exception do
        begin
          FState := ssError;
          Info := FScripts[ScriptName];
          Info.State := ssError;
          Info.Error := E.Message;
          FScripts[ScriptName] := Info;
          AddOutput('Script error: ' + E.Message);
        end;
      end;
    end
  );
  FScriptThread.FreeOnTerminate := True;
  FScriptThread.Start;
end;

procedure TScriptEngine.StopScript;
var
  Info: TScriptInfo;
begin
  FState := ssStopped;
  if FCurrentScript <> '' then
  begin
    if FScripts.TryGetValue(FCurrentScript, Info) then
    begin
      Info.State := ssStopped;
      FScripts[FCurrentScript] := Info;
    end;
    AddOutput('Script stopped: ' + FCurrentScript);
  end;
end;

procedure TScriptEngine.PauseScript;
begin
  if FState = ssRunning then
  begin
    FState := ssPaused;
    AddOutput('Script paused');
  end;
end;

procedure TScriptEngine.ResumeScript;
begin
  if FState = ssPaused then
  begin
    FState := ssRunning;
    AddOutput('Script resumed');
  end;
end;

function TScriptEngine.ListScripts(const Directory: string): TArray<string>;
var
  Files: TStringDynArray;
  I: Integer;
begin
  if TDirectory.Exists(Directory) then
  begin
    Files := TDirectory.GetFiles(Directory, '*.pas');
    SetLength(Result, Length(Files));
    for I := 0 to High(Files) do
    begin
      Result[I] := TPath.GetFileNameWithoutExtension(Files[I]);
      LoadScript(Files[I]);
    end;
  end
  else
    SetLength(Result, 0);
end;

function TScriptEngine.GetScriptInfo: TScriptInfo;
begin
  if (FCurrentScript <> '') and FScripts.ContainsKey(FCurrentScript) then
    Result := FScripts[FCurrentScript]
  else
  begin
    Result.Name := '';
    Result.State := ssIdle;
  end;
end;

function TScriptEngine.GetOutput: TStringList;
begin
  Result := FOutput;
end;

procedure TScriptEngine.ClearOutput;
begin
  FOutput.Clear;
end;

procedure TScriptEngine.Print(const Msg: string);
begin
  AddOutput(Msg);
end;

procedure TScriptEngine.Delay(Ms: Integer);
begin
  while (Ms > 0) and (FState = ssRunning) do
  begin
    Sleep(Min(Ms, 100));
    Dec(Ms, 100);
  end;
end;

{ TScriptAPI }

class procedure TScriptAPI.RegisterAPI(AEngine: TScriptEngine);
begin
  { Register built-in API functions for scripts.
    In production with PaxCompiler/DWScript:
    - Bot: TL2Control reference
    - World: TGameWorld reference
    - Me: function returning TL2Char
    - Target: function returning TL2Live
    - Print(msg): console output
    - Delay(ms): wait with cancellation
    - CharList, NpcList, DropList: arrays
    - Inventory: item array
    - Party: TL2Party
    - Running: Boolean check
    - Lock/Unlock: thread safety }
end;

end.
