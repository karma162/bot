"""FastAPI web dashboard for L2Bot management."""

from __future__ import annotations

import asyncio
import json
import os
from pathlib import Path
from typing import Any

from fastapi import FastAPI, Request, WebSocket, WebSocketDisconnect
from fastapi.responses import HTMLResponse, JSONResponse

from l2bot.bot.engine import BotEngine

app = FastAPI(title="L2Bot Dashboard", version="0.1.0")

# Global bot engine instance
_engine: BotEngine | None = None
_ws_clients: list[WebSocket] = []


def get_engine() -> BotEngine:
    global _engine
    if _engine is None:
        _engine = BotEngine()
    return _engine


def set_engine(engine: BotEngine) -> None:
    global _engine
    _engine = engine


async def broadcast_ws(event: str, data: Any = None) -> None:
    msg = json.dumps({"event": event, "data": data})
    disconnected = []
    for ws in _ws_clients:
        try:
            await ws.send_text(msg)
        except Exception:
            disconnected.append(ws)
    for ws in disconnected:
        _ws_clients.remove(ws)


# ── API Endpoints ──

@app.get("/", response_class=HTMLResponse)
async def index():
    html_path = Path(__file__).parent / "templates" / "index.html"
    return HTMLResponse(content=html_path.read_text())


@app.get("/api/status")
async def get_status():
    engine = get_engine()
    me = engine.world.me
    return {
        "state": engine.state.name,
        "character": {
            "name": me.name,
            "level": me.level,
            "class_id": me.class_id,
            "hp": me.hp,
            "mp": me.mp,
            "cp": me.cp if hasattr(me, "cp") else 0,
            "cur_hp": me.cur_hp,
            "max_hp": me.max_hp,
            "cur_mp": me.cur_mp,
            "max_mp": me.max_mp,
            "x": me.x,
            "y": me.y,
            "z": me.z,
            "exp": me.exp,
            "sp": me.sp,
            "is_dead": me.dead,
        },
        "target": {
            "name": engine.world.target.name if engine.world.target else "",
            "hp": engine.world.target.hp if engine.world.target else 0,
            "oid": engine.world.target.object_id if engine.world.target else 0,
        } if engine.world.target else None,
        "stats": {
            "nearby_players": len(engine.world.chars),
            "nearby_npcs": len(engine.world.npcs),
            "nearby_drops": len(engine.world.drops),
            "inventory_items": len(engine.world.inventory),
            "skills_count": len(engine.world.skills),
            "party_size": engine.world.party.size,
        },
    }


@app.get("/api/config")
async def get_config():
    engine = get_engine()
    cfg = engine.config
    return {
        "login_host": cfg.login_host,
        "login_port": cfg.login_port,
        "username": cfg.username,
        "server_id": cfg.server_id,
        "char_index": cfg.char_index,
        "auto_target": cfg.auto_target,
        "auto_attack": cfg.auto_attack,
        "auto_pickup": cfg.auto_pickup,
        "auto_soulshot": cfg.auto_soulshot,
        "soulshot_id": cfg.soulshot_id,
        "target_range": cfg.target_range,
        "pickup_range": cfg.pickup_range,
        "hp_potion_percent": cfg.hp_potion_percent,
        "hp_potion_id": cfg.hp_potion_id,
        "mp_potion_percent": cfg.mp_potion_percent,
        "mp_potion_id": cfg.mp_potion_id,
        "combat_skills": cfg.combat_skills,
        "buff_skills": cfg.buff_skills,
        "return_to_spot": cfg.return_to_spot,
    }


@app.post("/api/config")
async def update_config(request: Request):
    engine = get_engine()
    data = await request.json()
    cfg = engine.config
    for key, value in data.items():
        if hasattr(cfg, key):
            setattr(cfg, key, value)
    return {"status": "ok"}


@app.post("/api/connect")
async def connect(request: Request):
    data = await request.json()
    engine = get_engine()
    engine.config.login_host = data.get("host", engine.config.login_host)
    engine.config.login_port = data.get("port", engine.config.login_port)
    engine.config.username = data.get("username", engine.config.username)
    engine.config.password = data.get("password", "")
    engine.config.server_id = data.get("server_id", engine.config.server_id)
    engine.config.char_index = data.get("char_index", engine.config.char_index)

    success = await engine.login()
    if success:
        await engine.select_character()
        asyncio.create_task(engine.start_bot())
        return {"status": "connected", "character": engine.world.me.name}
    return JSONResponse({"status": "error", "error": "Login failed"}, status_code=400)


@app.post("/api/disconnect")
async def disconnect():
    engine = get_engine()
    await engine.disconnect()
    return {"status": "disconnected"}


@app.post("/api/start")
async def start_bot():
    engine = get_engine()
    asyncio.create_task(engine.start_bot())
    return {"status": "started"}


@app.post("/api/stop")
async def stop_bot():
    engine = get_engine()
    await engine.stop_bot()
    return {"status": "stopped"}


@app.get("/api/inventory")
async def get_inventory():
    engine = get_engine()
    items = []
    for item in engine.world.inventory:
        items.append({
            "oid": item.object_id,
            "item_id": item.item_id,
            "name": item.name,
            "count": item.count,
            "enchant": item.enchant_level,
            "equipped": item.is_equipped,
            "grade": item.grade,
        })
    return {"items": items}


@app.get("/api/skills")
async def get_skills():
    engine = get_engine()
    skills = []
    for skill in engine.world.skills:
        skills.append({
            "id": skill.skill_id,
            "name": skill.name,
            "level": skill.level,
            "passive": skill.is_passive,
            "disabled": skill.is_disabled,
            "on_cooldown": skill.on_cooldown,
        })
    return {"skills": skills}


@app.get("/api/nearby")
async def get_nearby():
    engine = get_engine()
    players = []
    for char in engine.world.chars:
        players.append({
            "oid": char.object_id,
            "name": char.name,
            "level": char.level,
            "hp": char.hp,
            "x": char.x,
            "y": char.y,
            "z": char.z,
            "distance": engine.world.me.dist_to(obj=char),
        })
    npcs = []
    for npc in engine.world.npcs:
        npcs.append({
            "oid": npc.object_id,
            "name": npc.name,
            "npc_id": npc.npc_id,
            "level": npc.level,
            "hp": npc.hp,
            "x": npc.x,
            "y": npc.y,
            "z": npc.z,
            "distance": engine.world.me.dist_to(obj=npc),
            "attackable": npc.is_attackable,
            "dead": npc.dead,
        })
    return {"players": players, "npcs": npcs}


@app.get("/api/scripts")
async def list_scripts():
    engine = get_engine()
    scripts_dir = os.environ.get("L2BOT_SCRIPTS_DIR", "scripts")
    from l2bot.scripting.engine import ScriptEngine
    se = ScriptEngine(engine)
    scripts = se.list_scripts(scripts_dir)
    return {"scripts": [{"name": s.name, "path": s.path, "state": s.state.name} for s in scripts]}


@app.post("/api/scripts/run")
async def run_script(request: Request):
    data = await request.json()
    engine = get_engine()
    from l2bot.scripting.engine import ScriptEngine
    se = ScriptEngine(engine)
    script_path = data.get("path", "")
    if not script_path:
        return JSONResponse({"error": "No script path provided"}, status_code=400)
    await se.run_script_async(script_path)
    return {"status": "started"}


@app.post("/api/scripts/exec")
async def exec_code(request: Request):
    data = await request.json()
    code = data.get("code", "")
    engine = get_engine()
    from l2bot.scripting.engine import ScriptEngine
    se = ScriptEngine(engine)
    result = await se.run_code(code)
    return {"result": result}


@app.get("/api/scripts/output")
async def get_script_output():
    engine = get_engine()
    from l2bot.scripting.engine import ScriptEngine
    se = ScriptEngine(engine)
    return {"output": se.get_output()}


# ── WebSocket for real-time updates ──

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await websocket.accept()
    _ws_clients.append(websocket)
    try:
        while True:
            data = await websocket.receive_text()
            msg = json.loads(data)
            if msg.get("type") == "ping":
                await websocket.send_text(json.dumps({"event": "pong"}))
    except WebSocketDisconnect:
        _ws_clients.remove(websocket)
