{ Auto Farm Script
  Automatically targets, attacks mobs, picks up drops,
  uses potions when HP/MP is low, returns to farming spot. }

program auto_farm;

var
  StartX, StartY, StartZ: Integer;
  MaxRange: Integer;
  HPPotionPercent: Integer;
  MPPotionPercent: Integer;

begin
  Print('Auto Farm script started');

  StartX := Me.X;
  StartY := Me.Y;
  StartZ := Me.Z;
  MaxRange := 2000;
  HPPotionPercent := 50;
  MPPotionPercent := 30;

  Print(Format('Farm spot: %d, %d, %d', [StartX, StartY, StartZ]));

  while Running do
  begin
    { Check if dead }
    if Me.Dead then
    begin
      Print('Dead! Waiting for resurrect...');
      Delay(5000);
      Continue;
    end;

    { HP Potion }
    if Me.HPPercent < HPPotionPercent then
    begin
      Bot.UseItem(1539); { Greater Healing Potion }
      Delay(500);
    end;

    { MP Potion }
    if Me.MPPercent < MPPotionPercent then
    begin
      Bot.UseItem(728); { Mana Potion }
      Delay(500);
    end;

    { Pick up drops }
    Bot.Pickup(250, 150);

    { Find and attack target }
    if Target = nil then
    begin
      if not Bot.AutoTarget(MaxRange, 300) then
      begin
        { No targets, return to spot }
        if Me.DistTo(StartX, StartY, StartZ) > 100 then
        begin
          Print('No targets, returning to spot');
          Bot.MoveTo(StartX, StartY, StartZ);
        end;
        Delay(2000);
        Continue;
      end;
    end;

    if (Target <> nil) and (not Target.Dead) then
    begin
      Bot.Attack(1500);
    end
    else if (Target <> nil) and Target.Dead then
    begin
      Bot.CancelTarget;
      Delay(300);
    end;

    { Check distance from spot }
    if Me.DistTo(StartX, StartY, StartZ) > MaxRange then
    begin
      Print('Too far from spot, returning');
      Bot.CancelTarget;
      Bot.MoveTo(StartX, StartY, StartZ);
    end;

    Delay(500);
  end;

  Print('Auto Farm script stopped');
end.
