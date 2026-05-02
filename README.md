# L2Bot - Lineage 2 Bot Framework

A Python-based Lineage 2 bot framework with headless game client, scripting engine, and web dashboard. Inspired by the Adrenaline Bot architecture.

> **Disclaimer**: This software is for educational purposes and private L2J/L2OFF servers only. Do not use on official servers or where botting is prohibited.

## Features

### Headless L2 Client
- Full login protocol (Blowfish + RSA authentication)
- Game server protocol (XOR cipher encryption/decryption)
- Character selection and world entry
- Complete packet handling for game events

### Game World Model
Mirrors the Adrenaline Bot API class hierarchy:
| Class | Description |
|-------|-------------|
| `L2Char` | Player characters (race, class, CP, stats) |
| `L2Npc` | NPCs and mobs (attackable, pet type) |
| `L2Item` | Inventory items (grade, enchant, equipped) |
| `L2Skill` | Character skills (cooldown, range, passive) |
| `L2Buff` | Active buffs/effects |
| `L2Drop` | Items on ground |
| `L2StaticObject` | Doors, signs |
| `L2Party` | Party management |

### Bot Controller (L2Control)
High-level API matching Adrenaline Bot's `TL2Control`:

```python
# Movement
await bot.move_to(x, y, z)
await bot.move_to_target()
await bot.unstuck()
await bot.go_home()

# Combat
await bot.attack()
await bot.use_skill(skill_id=1234)
await bot.auto_target(range_val=2000)

# Items
await bot.use_item(item_id=1539)
await bot.pickup()
await bot.auto_soulshot(item_id=1467)

# Social
await bot.say("Hello!", chat_type=ChatType.ALL)
await bot.party_invite("PlayerName")
```

### Python Scripting Engine
Write automation scripts in Python with full access to the bot API:

```python
# scripts/auto_farm.py
async def main():
    Print(f"Farming with {Me.name} (Level {Me.level})")

    while Script.Running:
        if Me.hp < 50:
            await Bot.use_item(item_id=1539)

        await Bot.pickup(range_val=300)

        if Script.Target is None or Script.Target.dead:
            await Bot.auto_target(range_val=2000)

        if Script.Target and not Script.Target.dead:
            await Bot.attack(pause_time=1500)

        await Delay(500)
```

Available scripting variables:
- `Bot` - L2Control instance (movement, combat, targeting, items)
- `World` - GameWorld (me, chars, npcs, items, skills)
- `Me` - Current character shortcut
- `Target` - Current target shortcut
- `CharList` / `NpcList` / `DropList` - Nearby objects
- `SkillList` / `Inventory` - Character data
- `Delay(ms)` - Async sleep
- `Print(...)` - Script output
- `Script.Running` / `Script.Stop()` - Script lifecycle

### Web Dashboard
Real-time web UI for bot management:
- Character stats (HP/MP/CP bars, XP, position)
- Nearby players & NPCs with targeting
- Inventory & skills view
- Script management (load, run, stop)
- Python console (REPL)
- Bot configuration (auto-target, auto-attack, potions, ranges)
- WebSocket for real-time updates

## Installation

```bash
# Clone the repo
git clone <repo-url>
cd l2bot

# Install with pip
pip install -e ".[dev]"

# Or with uv
uv pip install -e ".[dev]"
```

## Usage

### Web Dashboard
```bash
l2bot dashboard --port 8080
```
Open `http://localhost:8080` in your browser.

### Headless Mode (CLI)
```bash
l2bot connect \
  --login-host 127.0.0.1 \
  --login-port 2106 \
  --username myaccount \
  --password mypassword \
  --server-id 1 \
  --char-index 0
```

### Run a Script
```bash
l2bot run-script scripts/auto_farm.py \
  --login-host 127.0.0.1 \
  --username myaccount \
  --password mypassword
```

## Project Structure

```
l2bot/
├── l2bot/
│   ├── protocol/          # L2 network protocol
│   │   ├── crypt.py       # Blowfish, RSA, GameCrypt, LoginCrypt
│   │   ├── packet.py      # Packet reader/writer
│   │   ├── login_client.py # Login server client
│   │   └── game_client.py  # Game server client
│   ├── models/            # Game world models
│   │   ├── game_objects.py # L2Char, L2Npc, L2Item, L2Skill, etc.
│   │   └── world.py       # GameWorld state manager
│   ├── bot/               # Bot logic
│   │   ├── controller.py  # L2Control (high-level API)
│   │   └── engine.py      # BotEngine (orchestrator)
│   ├── scripting/         # Scripting engine
│   │   └── engine.py      # ScriptEngine + ScriptAPI
│   ├── web/               # Web dashboard
│   │   ├── app.py         # FastAPI application
│   │   └── templates/     # HTML templates
│   ├── data/              # Game constants
│   │   └── constants.py   # Classes, races, items, etc.
│   └── cli.py             # CLI entry point
├── scripts/               # Example bot scripts
│   ├── auto_farm.py       # Auto-farming
│   ├── auto_buff.py       # Auto-buff maintenance
│   ├── patrol_route.py    # Patrol waypoint system
│   └── anti_pk.py         # Anti-PK detection
├── tests/                 # Test suite
├── pyproject.toml         # Project configuration
└── README.md
```

## Architecture

```
┌─────────────────────────────────────────┐
│           Web Dashboard (FastAPI)        │
│        Real-time UI + WebSocket          │
├─────────────────────────────────────────┤
│      Python Scripting Engine             │
│     (User scripts with Bot/World API)    │
├─────────────────────────────────────────┤
│          Bot Engine + L2Control          │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ │
│  │ Combat   │ │Movement  │ │  Items   │ │
│  │ Manager  │ │ Manager  │ │ Manager  │ │
│  └──────────┘ └──────────┘ └──────────┘ │
├─────────────────────────────────────────┤
│          Game World Model                │
│  L2Char | L2Npc | L2Item | L2Skill      │
├─────────────────────────────────────────┤
│     Network Protocol Layer               │
│  ┌──────────────┐ ┌──────────────────┐  │
│  │ Login Proto   │ │  Game Proto      │  │
│  │ (Blowfish+RSA)│ │  (XOR Cipher)    │  │
│  └──────────────┘ └──────────────────┘  │
└─────────────────────────────────────────┘
```

## API Reference

### L2Control Methods

| Category | Method | Description |
|----------|--------|-------------|
| Movement | `move_to(x, y, z)` | Move to coordinates |
| Movement | `move_to_target()` | Move toward current target |
| Movement | `unstuck()` | Use /unstuck |
| Movement | `go_home()` | Resurrect to town |
| Movement | `teleport(id)` | Teleport to location |
| Combat | `attack()` | Attack current target |
| Combat | `use_skill(skill_id)` | Use a skill |
| Combat | `auto_target(range)` | Target nearest mob |
| Combat | `find_enemy()` | Find attacking enemy |
| Items | `use_item(item_id)` | Use an item |
| Items | `pickup()` | Pick up nearby drops |
| Items | `auto_soulshot(id)` | Toggle auto soulshots |
| Target | `set_target(name/id/obj)` | Set target |
| Target | `cancel_target()` | Cancel current target |
| Target | `assist(name)` | Assist player's target |
| Social | `say(text, type)` | Send chat message |
| Social | `party_invite(name)` | Invite to party |

## Testing

```bash
pytest tests/ -v
```

## License

MIT License - see LICENSE file.
