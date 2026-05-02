program L2Bot;

uses
  Vcl.Forms,
  MainForm in 'src\UI\MainForm.pas' {frmMain},
  L2Crypt in 'src\Protocol\L2Crypt.pas',
  L2Packet in 'src\Protocol\L2Packet.pas',
  L2LoginClient in 'src\Protocol\L2LoginClient.pas',
  L2GameClient in 'src\Protocol\L2GameClient.pas',
  L2Objects in 'src\Models\L2Objects.pas',
  L2World in 'src\Models\L2World.pas',
  L2Control in 'src\Bot\L2Control.pas',
  L2Engine in 'src\Bot\L2Engine.pas',
  L2Script in 'src\Scripting\L2Script.pas',
  L2Constants in 'src\Models\L2Constants.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'L2Bot';
  Application.CreateForm(TfrmMain, frmMain);
  Application.Run;
end.
