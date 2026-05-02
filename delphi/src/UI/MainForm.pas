{ MainForm - L2Bot VCL GUI
  Main application window with connection settings, character info,
  nearby objects, inventory, skills, bot settings, and script execution. }

unit MainForm;

interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Variants,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs,
  Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Grids,
  L2Objects, L2World, L2Control, L2Engine, L2Script, L2Constants;

type
  TfrmMain = class(TForm)
    { Connection Panel }
    pnlConnection: TPanel;
    lblLoginHost: TLabel;
    edtLoginHost: TEdit;
    lblLoginPort: TLabel;
    edtLoginPort: TEdit;
    lblUsername: TLabel;
    edtUsername: TEdit;
    lblPassword: TLabel;
    edtPassword: TEdit;
    lblServerID: TLabel;
    edtServerID: TEdit;
    lblCharIndex: TLabel;
    edtCharIndex: TEdit;
    btnConnect: TButton;
    btnDisconnect: TButton;

    { Character Panel }
    pnlCharacter: TPanel;
    lblCharName: TLabel;
    lblLevel: TLabel;
    lblClass: TLabel;
    lblPosition: TLabel;
    pbHP: TProgressBar;
    pbMP: TProgressBar;
    pbCP: TProgressBar;
    lblHP: TLabel;
    lblMP: TLabel;
    lblCP: TLabel;
    lblExp: TLabel;
    lblSP: TLabel;

    { Main Tab Control }
    pcMain: TPageControl;
    tsNearby: TTabSheet;
    tsInventory: TTabSheet;
    tsSkills: TTabSheet;
    tsScripts: TTabSheet;
    tsLog: TTabSheet;

    { Nearby Tab }
    sgNpcs: TStringGrid;
    sgPlayers: TStringGrid;
    lblNpcs: TLabel;
    lblPlayers: TLabel;

    { Inventory Tab }
    sgInventory: TStringGrid;

    { Skills Tab }
    sgSkills: TStringGrid;

    { Scripts Tab }
    lstScripts: TListBox;
    btnLoadScript: TButton;
    btnRunScript: TButton;
    btnStopScript: TButton;
    lblScriptStatus: TLabel;
    memoScriptOutput: TMemo;

    { Log Tab }
    memoLog: TMemo;

    { Bot Settings Panel }
    pnlBotSettings: TPanel;
    chkAutoTarget: TCheckBox;
    chkAutoAttack: TCheckBox;
    chkAutoPickup: TCheckBox;
    chkAutoSoulshot: TCheckBox;
    chkReturnToSpot: TCheckBox;
    lblTargetRange: TLabel;
    edtTargetRange: TEdit;
    lblPickupRange: TLabel;
    edtPickupRange: TEdit;
    lblHPPotion: TLabel;
    edtHPPotionPct: TEdit;
    lblMPPotion: TLabel;
    edtMPPotionPct: TEdit;
    btnStartBot: TButton;
    btnStopBot: TButton;

    { Target Panel }
    pnlTarget: TPanel;
    lblTargetName: TLabel;
    pbTargetHP: TProgressBar;
    lblTargetHP: TLabel;
    lblTargetLevel: TLabel;

    { Status Bar }
    StatusBar: TStatusBar;

    { Timer }
    tmrUpdate: TTimer;

    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure btnConnectClick(Sender: TObject);
    procedure btnDisconnectClick(Sender: TObject);
    procedure btnStartBotClick(Sender: TObject);
    procedure btnStopBotClick(Sender: TObject);
    procedure btnLoadScriptClick(Sender: TObject);
    procedure btnRunScriptClick(Sender: TObject);
    procedure btnStopScriptClick(Sender: TObject);
    procedure tmrUpdateTimer(Sender: TObject);
  private
    FEngine: TL2BotEngine;
    FScriptEngine: TScriptEngine;
    procedure InitGrids;
    procedure UpdateCharInfo;
    procedure UpdateTargetInfo;
    procedure UpdateNearbyList;
    procedure UpdateInventoryList;
    procedure UpdateSkillList;
    procedure UpdateBotStatus;
    procedure ApplyBotSettings;
    procedure OnEngineLog(Sender: TObject; const Msg: string);
    procedure OnStateChange(Sender: TObject; State: TBotState);
    procedure OnScriptOutput(const Line: string);
    procedure AddLog(const Msg: string);
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.dfm}

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  FEngine := TL2BotEngine.Create;
  FEngine.OnLog := OnEngineLog;
  FEngine.OnStateChange := OnStateChange;

  { Set default values }
  edtLoginHost.Text := '127.0.0.1';
  edtLoginPort.Text := '2106';
  edtServerID.Text := '1';
  edtCharIndex.Text := '0';
  edtTargetRange.Text := '2000';
  edtPickupRange.Text := '250';
  edtHPPotionPct.Text := '50';
  edtMPPotionPct.Text := '30';

  chkAutoTarget.Checked := True;
  chkAutoAttack.Checked := True;
  chkAutoPickup.Checked := True;
  chkReturnToSpot.Checked := True;

  InitGrids;
  StatusBar.SimpleText := 'Disconnected';
  Caption := 'L2Bot - Lineage 2 Bot';
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  FScriptEngine.Free;
  FEngine.Free;
end;

procedure TfrmMain.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  if FEngine.State <> bsDisconnected then
    FEngine.Disconnect;
end;

procedure TfrmMain.InitGrids;
begin
  { NPCs grid }
  sgNpcs.ColCount := 5;
  sgNpcs.RowCount := 2;
  sgNpcs.FixedRows := 1;
  sgNpcs.Cells[0, 0] := 'Name';
  sgNpcs.Cells[1, 0] := 'Level';
  sgNpcs.Cells[2, 0] := 'HP%';
  sgNpcs.Cells[3, 0] := 'Distance';
  sgNpcs.Cells[4, 0] := 'Action';

  { Players grid }
  sgPlayers.ColCount := 4;
  sgPlayers.RowCount := 2;
  sgPlayers.FixedRows := 1;
  sgPlayers.Cells[0, 0] := 'Name';
  sgPlayers.Cells[1, 0] := 'Level';
  sgPlayers.Cells[2, 0] := 'HP%';
  sgPlayers.Cells[3, 0] := 'Distance';

  { Inventory grid }
  sgInventory.ColCount := 5;
  sgInventory.RowCount := 2;
  sgInventory.FixedRows := 1;
  sgInventory.Cells[0, 0] := 'Item';
  sgInventory.Cells[1, 0] := 'Count';
  sgInventory.Cells[2, 0] := 'Enchant';
  sgInventory.Cells[3, 0] := 'Equipped';
  sgInventory.Cells[4, 0] := 'ID';

  { Skills grid }
  sgSkills.ColCount := 4;
  sgSkills.RowCount := 2;
  sgSkills.FixedRows := 1;
  sgSkills.Cells[0, 0] := 'Skill';
  sgSkills.Cells[1, 0] := 'Level';
  sgSkills.Cells[2, 0] := 'Type';
  sgSkills.Cells[3, 0] := 'Ready';
end;

procedure TfrmMain.btnConnectClick(Sender: TObject);
begin
  ApplyBotSettings;

  FEngine.Config.LoginHost := edtLoginHost.Text;
  FEngine.Config.LoginPort := StrToIntDef(edtLoginPort.Text, 2106);
  FEngine.Config.Username := edtUsername.Text;
  FEngine.Config.Password := edtPassword.Text;
  FEngine.Config.ServerID := StrToIntDef(edtServerID.Text, 1);
  FEngine.Config.CharIndex := StrToIntDef(edtCharIndex.Text, 0);

  btnConnect.Enabled := False;
  AddLog('Connecting...');

  TThread.CreateAnonymousThread(
    procedure
    begin
      if FEngine.Login then
      begin
        FEngine.SelectCharacter;
        TThread.Queue(nil,
          procedure
          begin
            AddLog('Connected!');
            btnConnect.Enabled := True;
          end);
      end
      else
        TThread.Queue(nil,
          procedure
          begin
            AddLog('Connection failed');
            btnConnect.Enabled := True;
          end);
    end
  ).Start;
end;

procedure TfrmMain.btnDisconnectClick(Sender: TObject);
begin
  FEngine.Disconnect;
end;

procedure TfrmMain.btnStartBotClick(Sender: TObject);
begin
  ApplyBotSettings;
  FEngine.StartBot;

  if FScriptEngine = nil then
  begin
    FScriptEngine := TScriptEngine.Create(FEngine);
    FScriptEngine.OnOutput := OnScriptOutput;
  end;
end;

procedure TfrmMain.btnStopBotClick(Sender: TObject);
begin
  FEngine.StopBot;
end;

procedure TfrmMain.btnLoadScriptClick(Sender: TObject);
var
  OD: TOpenDialog;
  Scripts: TArray<string>;
  S: string;
begin
  OD := TOpenDialog.Create(Self);
  try
    OD.Filter := 'Pascal Scripts|*.pas|All Files|*.*';
    OD.Title := 'Load Script';
    if OD.Execute then
    begin
      if FScriptEngine <> nil then
      begin
        FScriptEngine.LoadScript(OD.FileName);
        lstScripts.Items.Add(ChangeFileExt(ExtractFileName(OD.FileName), ''));
        AddLog('Script loaded: ' + OD.FileName);
      end;
    end;
  finally
    OD.Free;
  end;
end;

procedure TfrmMain.btnRunScriptClick(Sender: TObject);
begin
  if (FScriptEngine <> nil) and (lstScripts.ItemIndex >= 0) then
  begin
    FScriptEngine.RunScript(lstScripts.Items[lstScripts.ItemIndex]);
  end;
end;

procedure TfrmMain.btnStopScriptClick(Sender: TObject);
begin
  if FScriptEngine <> nil then
    FScriptEngine.StopScript;
end;

procedure TfrmMain.tmrUpdateTimer(Sender: TObject);
begin
  if FEngine.State in [bsInGame, bsRunning] then
  begin
    UpdateCharInfo;
    UpdateTargetInfo;
    UpdateNearbyList;
    UpdateBotStatus;

    if pcMain.ActivePage = tsInventory then
      UpdateInventoryList;
    if pcMain.ActivePage = tsSkills then
      UpdateSkillList;
  end;
end;

procedure TfrmMain.UpdateCharInfo;
var
  Me: TL2Char;
begin
  Me := FEngine.World.Me;
  lblCharName.Caption := Me.Name;
  lblLevel.Caption := Format('Level %d | %s', [Me.Level, GetClassName(Me.ClassID)]);
  lblPosition.Caption := Format('Pos: %d, %d, %d', [Me.X, Me.Y, Me.Z]);

  if Me.MaxHP > 0 then
  begin
    pbHP.Position := Me.HPPercent;
    lblHP.Caption := Format('HP: %.0f / %.0f', [Me.CurHP, Me.MaxHP]);
  end;
  if Me.MaxMP > 0 then
  begin
    pbMP.Position := Me.MPPercent;
    lblMP.Caption := Format('MP: %.0f / %.0f', [Me.CurMP, Me.MaxMP]);
  end;
  if Me.MaxCP > 0 then
  begin
    pbCP.Position := Me.CPPercent;
    lblCP.Caption := Format('CP: %.0f / %.0f', [Me.CurCP, Me.MaxCP]);
  end;

  lblExp.Caption := Format('EXP: %d', [Me.Exp]);
  lblSP.Caption := Format('SP: %d', [Me.SP]);
end;

procedure TfrmMain.UpdateTargetInfo;
var
  T: TL2Live;
begin
  T := FEngine.World.Target;
  if T <> nil then
  begin
    lblTargetName.Caption := T.Name;
    lblTargetLevel.Caption := Format('Lv. %d', [T.Level]);
    pbTargetHP.Position := T.HPPercent;
    lblTargetHP.Caption := Format('HP: %d%%', [T.HPPercent]);
  end
  else
  begin
    lblTargetName.Caption := 'No Target';
    lblTargetLevel.Caption := '';
    pbTargetHP.Position := 0;
    lblTargetHP.Caption := 'HP: -';
  end;
end;

procedure TfrmMain.UpdateNearbyList;
var
  NpcArr: TArray<TL2Npc>;
  CharArr: TArray<TL2Char>;
  I: Integer;
begin
  NpcArr := FEngine.World.Npcs.ToArray;
  sgNpcs.RowCount := Max(2, Length(NpcArr) + 1);
  for I := 0 to High(NpcArr) do
  begin
    sgNpcs.Cells[0, I + 1] := NpcArr[I].Name;
    sgNpcs.Cells[1, I + 1] := IntToStr(NpcArr[I].Level);
    sgNpcs.Cells[2, I + 1] := IntToStr(NpcArr[I].HPPercent);
    sgNpcs.Cells[3, I + 1] := Format('%.0f', [FEngine.World.Me.DistTo(NpcArr[I])]);
    if NpcArr[I].IsAttackable then
      sgNpcs.Cells[4, I + 1] := 'Target'
    else
      sgNpcs.Cells[4, I + 1] := '';
  end;

  CharArr := FEngine.World.Chars.ToArray;
  sgPlayers.RowCount := Max(2, Length(CharArr) + 1);
  for I := 0 to High(CharArr) do
  begin
    sgPlayers.Cells[0, I + 1] := CharArr[I].Name;
    sgPlayers.Cells[1, I + 1] := IntToStr(CharArr[I].Level);
    sgPlayers.Cells[2, I + 1] := IntToStr(CharArr[I].HPPercent);
    sgPlayers.Cells[3, I + 1] := Format('%.0f', [FEngine.World.Me.DistTo(CharArr[I])]);
  end;
end;

procedure TfrmMain.UpdateInventoryList;
var
  Items: TArray<TL2Item>;
  I: Integer;
begin
  Items := FEngine.World.Inventory.ToArray;
  sgInventory.RowCount := Max(2, Length(Items) + 1);
  for I := 0 to High(Items) do
  begin
    sgInventory.Cells[0, I + 1] := GetItemName(Items[I].ItemID);
    sgInventory.Cells[1, I + 1] := IntToStr(Items[I].Count);
    sgInventory.Cells[2, I + 1] := IntToStr(Items[I].EnchantLevel);
    if Items[I].IsEquipped then
      sgInventory.Cells[3, I + 1] := 'Yes'
    else
      sgInventory.Cells[3, I + 1] := 'No';
    sgInventory.Cells[4, I + 1] := IntToStr(Items[I].ItemID);
  end;
end;

procedure TfrmMain.UpdateSkillList;
var
  Pair: TPair<Integer, TL2Skill>;
  I: Integer;
begin
  I := 1;
  sgSkills.RowCount := Max(2, FEngine.World.Skills.Count + 1);
  for Pair in FEngine.World.Skills do
  begin
    sgSkills.Cells[0, I] := Format('[%d] %s', [Pair.Value.SkillID, Pair.Value.Name]);
    sgSkills.Cells[1, I] := IntToStr(Pair.Value.Level);
    if Pair.Value.IsPassive then
      sgSkills.Cells[2, I] := 'Passive'
    else
      sgSkills.Cells[2, I] := 'Active';
    if Pair.Value.Ready then
      sgSkills.Cells[3, I] := 'Ready'
    else
      sgSkills.Cells[3, I] := 'Cooldown';
    Inc(I);
    if I > sgSkills.RowCount then
      Break;
  end;
end;

procedure TfrmMain.UpdateBotStatus;
begin
  case FEngine.State of
    bsDisconnected: StatusBar.SimpleText := 'Disconnected';
    bsLoggingIn: StatusBar.SimpleText := 'Logging in...';
    bsServerSelect: StatusBar.SimpleText := 'Selecting server...';
    bsCharSelect: StatusBar.SimpleText := 'Character selection';
    bsInGame: StatusBar.SimpleText := 'In game (bot stopped)';
    bsRunning: StatusBar.SimpleText := 'Bot running';
    bsPaused: StatusBar.SimpleText := 'Bot paused';
  end;

  if FScriptEngine <> nil then
  begin
    case FScriptEngine.State of
      ssRunning: lblScriptStatus.Caption := 'Running: ' + FScriptEngine.CurrentScript;
      ssPaused: lblScriptStatus.Caption := 'Paused: ' + FScriptEngine.CurrentScript;
      ssStopped: lblScriptStatus.Caption := 'Stopped';
      ssError: lblScriptStatus.Caption := 'Error';
    else
      lblScriptStatus.Caption := 'Idle';
    end;
  end;
end;

procedure TfrmMain.ApplyBotSettings;
var
  Cfg: TBotConfig;
begin
  Cfg := FEngine.Config;
  Cfg.AutoTarget := chkAutoTarget.Checked;
  Cfg.AutoAttack := chkAutoAttack.Checked;
  Cfg.AutoPickup := chkAutoPickup.Checked;
  Cfg.AutoSoulshot := chkAutoSoulshot.Checked;
  Cfg.ReturnToSpot := chkReturnToSpot.Checked;
  Cfg.TargetRange := StrToIntDef(edtTargetRange.Text, 2000);
  Cfg.PickupRange := StrToIntDef(edtPickupRange.Text, 250);
  Cfg.HPPotionPercent := StrToIntDef(edtHPPotionPct.Text, 50);
  Cfg.MPPotionPercent := StrToIntDef(edtMPPotionPct.Text, 30);
  FEngine.Config := Cfg;
end;

procedure TfrmMain.OnEngineLog(Sender: TObject; const Msg: string);
begin
  TThread.Queue(nil,
    procedure
    begin
      AddLog(Msg);
    end);
end;

procedure TfrmMain.OnStateChange(Sender: TObject; State: TBotState);
begin
  TThread.Queue(nil,
    procedure
    begin
      UpdateBotStatus;
      btnConnect.Enabled := State = bsDisconnected;
      btnDisconnect.Enabled := State <> bsDisconnected;
      btnStartBot.Enabled := State = bsInGame;
      btnStopBot.Enabled := State = bsRunning;
    end);
end;

procedure TfrmMain.OnScriptOutput(const Line: string);
begin
  TThread.Queue(nil,
    procedure
    begin
      memoScriptOutput.Lines.Add(Line);
    end);
end;

procedure TfrmMain.AddLog(const Msg: string);
begin
  memoLog.Lines.Add(FormatDateTime('hh:nn:ss', Now) + ' ' + Msg);
end;

end.
