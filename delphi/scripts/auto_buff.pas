{ Auto Buff Script
  Monitors active buffs and re-applies when they expire.
  Configure buff list below. }

program auto_buff;

type
  TBuffInfo = record
    SkillID: Integer;
    Name: string;
  end;

var
  Buffs: array[0..5] of TBuffInfo;
  BuffCount: Integer;
  I: Integer;
  CheckInterval: Integer;

begin
  Print('Auto Buff script started');

  { Configure buff list - adjust to your character }
  BuffCount := 4;
  Buffs[0].SkillID := 1036; Buffs[0].Name := 'Magic Barrier';
  Buffs[1].SkillID := 1040; Buffs[1].Name := 'Shield';
  Buffs[2].SkillID := 1035; Buffs[2].Name := 'Mental Shield';
  Buffs[3].SkillID := 1068; Buffs[3].Name := 'Might';

  CheckInterval := 10000; { Check every 10 seconds }

  while Running do
  begin
    if Me.Dead then
    begin
      Delay(3000);
      Continue;
    end;

    for I := 0 to BuffCount - 1 do
    begin
      if not Running then
        Break;

      if not Me.HasBuff(Buffs[I].SkillID) then
      begin
        Print('Rebuffing: ' + Buffs[I].Name);
        Bot.CancelTarget;
        Bot.SetTarget(Me.ObjectID);
        Delay(300);
        Bot.UseSkill(Buffs[I].SkillID);
        Delay(3000);
      end;
    end;

    Delay(CheckInterval);
  end;

  Print('Auto Buff script stopped');
end.
