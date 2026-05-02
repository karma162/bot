{ L2Constants - Game data constants: classes, races, items, skills }

unit L2Constants;

interface

function GetRaceName(RaceID: Integer): string;
function GetClassName(ClassID: Integer): string;
function GetItemName(ItemID: Integer): string;

implementation

function GetRaceName(RaceID: Integer): string;
begin
  case RaceID of
    0: Result := 'Human';
    1: Result := 'Elf';
    2: Result := 'Dark Elf';
    3: Result := 'Orc';
    4: Result := 'Dwarf';
    5: Result := 'Kamael';
  else
    Result := Format('Unknown(%d)', [RaceID]);
  end;
end;

function GetClassName(ClassID: Integer): string;
begin
  case ClassID of
    0: Result := 'Human Fighter';
    1: Result := 'Warrior';
    2: Result := 'Gladiator';
    3: Result := 'Warlord';
    4: Result := 'Human Knight';
    5: Result := 'Paladin';
    6: Result := 'Dark Avenger';
    7: Result := 'Rogue';
    8: Result := 'Treasure Hunter';
    9: Result := 'Hawkeye';
    10: Result := 'Human Mystic';
    11: Result := 'Human Wizard';
    12: Result := 'Sorcerer';
    13: Result := 'Necromancer';
    14: Result := 'Warlock';
    15: Result := 'Cleric';
    16: Result := 'Bishop';
    17: Result := 'Prophet';
    88: Result := 'Duelist';
    89: Result := 'Dreadnought';
    90: Result := 'Phoenix Knight';
    91: Result := 'Hell Knight';
    92: Result := 'Sagittarius';
    93: Result := 'Adventurer';
    94: Result := 'Archmage';
    95: Result := 'Soultaker';
    96: Result := 'Arcana Lord';
    97: Result := 'Cardinal';
    98: Result := 'Hierophant';
    113: Result := 'Titan';
    114: Result := 'Grand Khavatari';
    117: Result := 'Fortune Seeker';
    118: Result := 'Maestro';
  else
    Result := Format('Class#%d', [ClassID]);
  end;
end;

function GetItemName(ItemID: Integer): string;
begin
  case ItemID of
    57: Result := 'Adena';
    1539: Result := 'Greater Healing Potion';
    1540: Result := 'Quick Healing Potion';
    728: Result := 'Mana Potion';
    726: Result := 'Scroll of Escape';
    3936: Result := 'Blessed Scroll of Escape';
    1835: Result := 'Soulshot: No Grade';
    1463: Result := 'Soulshot: D-Grade';
    1464: Result := 'Soulshot: C-Grade';
    1465: Result := 'Soulshot: B-Grade';
    1466: Result := 'Soulshot: A-Grade';
    1467: Result := 'Soulshot: S-Grade';
  else
    Result := Format('Item#%d', [ItemID]);
  end;
end;

end.
