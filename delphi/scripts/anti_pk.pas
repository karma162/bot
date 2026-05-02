{ Anti-PK Script
  Detects nearby players and takes defensive action.
  Options: alert, retreat to safe spot, or logout. }

program anti_pk;

var
  SafeX, SafeY, SafeZ: Integer;
  DetectRange: Integer;
  Action: Integer; { 0=alert, 1=retreat, 2=logout }
  CheckInterval: Integer;
  Player: TL2Char;
  Players: array of TL2Char;
  I: Integer;

begin
  Print('Anti-PK script started');

  { Configuration }
  SafeX := Me.X;
  SafeY := Me.Y;
  SafeZ := Me.Z;
  DetectRange := 2000;
  Action := 1; { 0=alert only, 1=retreat, 2=logout }
  CheckInterval := 2000;

  Print(Format('Safe spot: %d, %d, %d', [SafeX, SafeY, SafeZ]));
  Print(Format('Detection range: %d', [DetectRange]));

  while Running do
  begin
    Players := CharList;

    for I := 0 to Length(Players) - 1 do
    begin
      Player := Players[I];
      if Player.ObjectID = Me.ObjectID then
        Continue;

      if Me.DistTo(Player) <= DetectRange then
      begin
        Print(Format('PLAYER DETECTED: %s (Lv.%d) at distance %.0f',
          [Player.Name, Player.Level, Me.DistTo(Player)]));

        case Action of
          0: { Alert only }
          begin
            Print('WARNING: Player nearby!');
          end;
          1: { Retreat }
          begin
            Print('Retreating to safe spot!');
            Bot.CancelTarget;
            Bot.MoveTo(SafeX, SafeY, SafeZ, 15000);
            Delay(5000);
          end;
          2: { Logout }
          begin
            Print('Emergency logout!');
            Bot.CancelTarget;
            { Use Scroll of Escape }
            Bot.UseItem(726);
            Delay(20000);
          end;
        end;
      end;
    end;

    Delay(CheckInterval);
  end;

  Print('Anti-PK script stopped');
end.
