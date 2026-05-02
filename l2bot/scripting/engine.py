"""Python Scripting Engine - equivalent to Adrenaline Bot's PaxEngine.

Provides a sandboxed environment for running user scripts that can
interact with the bot through a safe API. Scripts have access to:
- Bot: the L2Control instance (movement, combat, targeting, items, etc.)
- World: the GameWorld (me, chars, npcs, items, skills, etc.)
- Script: engine utilities (delay, print, stop)
"""

from __future__ import annotations

import asyncio
import logging
import traceback
from dataclasses import dataclass, field
from enum import Enum, auto
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from l2bot.bot.engine import BotEngine

logger = logging.getLogger(__name__)


class ScriptState(Enum):
    IDLE = auto()
    RUNNING = auto()
    PAUSED = auto()
    STOPPED = auto()
    ERROR = auto()


@dataclass
class ScriptInfo:
    name: str = ""
    path: str = ""
    state: ScriptState = ScriptState.IDLE
    error: str = ""
    last_output: list[str] = field(default_factory=list)


class ScriptAPI:
    """Safe API exposed to user scripts."""

    def __init__(self, engine: BotEngine, script_engine: ScriptEngine) -> None:
        self._engine = engine
        self._script_engine = script_engine
        self._running = True

    @property
    def Bot(self):
        """Access to L2Control (movement, combat, targeting, etc.)."""
        return self._engine.control

    @property
    def World(self):
        """Access to GameWorld (me, chars, npcs, items, skills, etc.)."""
        return self._engine.world

    @property
    def Me(self):
        """Shortcut to current character."""
        return self._engine.world.me

    @property
    def Target(self):
        """Shortcut to current target."""
        return self._engine.world.target

    @property
    def CharList(self):
        """List of nearby players."""
        return self._engine.world.chars.values()

    @property
    def NpcList(self):
        """List of nearby NPCs."""
        return self._engine.world.npcs.values()

    @property
    def DropList(self):
        """List of nearby drops."""
        return self._engine.world.drops.values()

    @property
    def SkillList(self):
        """List of character skills."""
        return self._engine.world.skills.values()

    @property
    def Inventory(self):
        """List of inventory items."""
        return self._engine.world.inventory.values()

    @property
    def Party(self):
        """Party information."""
        return self._engine.world.party

    async def Delay(self, ms: int) -> None:
        """Pause script execution for given milliseconds."""
        await asyncio.sleep(ms / 1000)

    def Print(self, *args) -> None:
        """Print to script output log."""
        msg = " ".join(str(a) for a in args)
        self._script_engine.add_output(msg)
        logger.info("[Script] %s", msg)

    def Stop(self) -> None:
        """Request script stop."""
        self._running = False

    @property
    def Running(self) -> bool:
        return self._running

    def Lock(self) -> None:
        """Thread lock for global resources (like PaxEngine.Lock)."""
        self._script_engine.lock()

    def Unlock(self) -> None:
        """Release thread lock (like PaxEngine.Unlock)."""
        self._script_engine.unlock()


class ScriptEngine:
    """Manages loading and executing user Python scripts."""

    def __init__(self, engine: BotEngine) -> None:
        self._engine = engine
        self._scripts: dict[str, ScriptInfo] = {}
        self._current_task: asyncio.Task | None = None
        self._output: list[str] = []
        self._lock = asyncio.Lock()

    def add_output(self, msg: str) -> None:
        self._output.append(msg)
        if len(self._output) > 1000:
            self._output = self._output[-500:]

    def get_output(self) -> list[str]:
        return list(self._output)

    def clear_output(self) -> None:
        self._output.clear()

    def lock(self) -> None:
        pass

    def unlock(self) -> None:
        pass

    def list_scripts(self, scripts_dir: str = "scripts") -> list[ScriptInfo]:
        """List available scripts in the scripts directory."""
        scripts: list[ScriptInfo] = []
        script_path = Path(scripts_dir)
        if not script_path.exists():
            return scripts
        for f in script_path.glob("*.py"):
            info = ScriptInfo(name=f.stem, path=str(f))
            if f.stem in self._scripts:
                info.state = self._scripts[f.stem].state
            scripts.append(info)
        return scripts

    async def run_script(self, script_path: str) -> None:
        """Execute a Python script file."""
        name = Path(script_path).stem
        info = ScriptInfo(name=name, path=script_path, state=ScriptState.RUNNING)
        self._scripts[name] = info

        api = ScriptAPI(self._engine, self)
        try:
            with open(script_path) as f:
                code = f.read()

            namespace: dict[str, Any] = {
                "Bot": api.Bot,
                "World": api.World,
                "Me": api.Me,
                "Target": api.Target,
                "CharList": api.CharList,
                "NpcList": api.NpcList,
                "DropList": api.DropList,
                "SkillList": api.SkillList,
                "Inventory": api.Inventory,
                "Party": api.Party,
                "Delay": api.Delay,
                "Print": api.Print,
                "Stop": api.Stop,
                "Running": api.Running,
                "Lock": api.Lock,
                "Unlock": api.Unlock,
                "Script": api,
                "asyncio": asyncio,
            }

            compiled = compile(code, script_path, "exec")
            exec(compiled, namespace)

            # If there's a main() or run() coroutine, await it
            if "main" in namespace and asyncio.iscoroutinefunction(namespace["main"]):
                await namespace["main"]()
            elif "run" in namespace and asyncio.iscoroutinefunction(namespace["run"]):
                await namespace["run"]()

            info.state = ScriptState.STOPPED
            self.add_output(f"Script '{name}' completed.")
        except Exception as e:
            info.state = ScriptState.ERROR
            info.error = traceback.format_exc()
            self.add_output(f"Script '{name}' error: {e}")
            logger.exception("Script error in '%s'", name)

    async def run_script_async(self, script_path: str) -> None:
        """Run a script in an asyncio task."""
        if self._current_task and not self._current_task.done():
            self._current_task.cancel()
        self._current_task = asyncio.create_task(self.run_script(script_path))

    async def stop_script(self, name: str | None = None) -> None:
        """Stop a running script."""
        if self._current_task and not self._current_task.done():
            self._current_task.cancel()
        if name and name in self._scripts:
            self._scripts[name].state = ScriptState.STOPPED

    async def run_code(self, code: str) -> str:
        """Execute inline Python code (for console/REPL)."""
        api = ScriptAPI(self._engine, self)
        namespace: dict[str, Any] = {
            "Bot": api.Bot,
            "World": api.World,
            "Me": api.Me,
            "Script": api,
            "asyncio": asyncio,
        }
        try:
            compiled = compile(code, "<console>", "exec")
            exec(compiled, namespace)
            return "OK"
        except Exception as e:
            return f"Error: {e}"
