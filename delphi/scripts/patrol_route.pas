{ Patrol Route Script
  Walks through a series of waypoints, farming mobs along the way.
  Configure waypoints for your preferred area. }

program patrol_route;

type
  TWaypoint = record
    X, Y, Z: Integer;
    Name: string;
  end;

var
  Waypoints: array[0..3] of TWaypoint;
  WaypointCount: Integer;
  CurrentWP: Integer;
  FarmAtWaypoint: Boolean;
  FarmTime: Integer;

begin
  Print('Patrol Route script started');

  { Configure waypoints - adjust for your area }
  WaypointCount := 4;
  Waypoints[0].X := 83000; Waypoints[0].Y := 148000; Waypoints[0].Z := -3400;
  Waypoints[0].Name := 'Point A';
  Waypoints[1].X := 84000; Waypoints[1].Y := 149000; Waypoints[1].Z := -3400;
  Waypoints[1].Name := 'Point B';
  Waypoints[2].X := 85000; Waypoints[2].Y := 148500; Waypoints[2].Z := -3400;
  Waypoints[2].Name := 'Point C';
  Waypoints[3].X := 84000; Waypoints[3].Y := 147500; Waypoints[3].Z := -3400;
  Waypoints[3].Name := 'Point D';

  FarmAtWaypoint := True;
  FarmTime := 30000; { Farm 30 seconds at each waypoint }
  CurrentWP := 0;

  while Running do
  begin
    if Me.Dead then
    begin
      Print('Dead! Waiting...');
      Delay(5000);
      Continue;
    end;

    Print('Moving to: ' + Waypoints[CurrentWP].Name);
    Bot.MoveTo(Waypoints[CurrentWP].X,
               Waypoints[CurrentWP].Y,
               Waypoints[CurrentWP].Z,
               10000);

    { Farm at waypoint }
    if FarmAtWaypoint then
    begin
      Print('Farming at ' + Waypoints[CurrentWP].Name);
      var FarmStart := GetTickCount;
      while Running and ((GetTickCount - FarmStart) < FarmTime) do
      begin
        Bot.Pickup(250, 150);

        if Target = nil then
          Bot.AutoTarget(1500, 300);

        if (Target <> nil) and (not Target.Dead) then
          Bot.Attack(1500)
        else if (Target <> nil) and Target.Dead then
        begin
          Bot.CancelTarget;
          Delay(300);
        end;

        { HP check }
        if Me.HPPercent < 50 then
          Bot.UseItem(1539);

        Delay(500);
      end;
    end;

    { Next waypoint }
    CurrentWP := (CurrentWP + 1) mod WaypointCount;
    Delay(500);
  end;

  Print('Patrol Route script stopped');
end.
