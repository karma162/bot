"""Bot Engine - main orchestrator that ties together all components.

Manages the game connection lifecycle, packet handlers, world state,
and bot behavior loop.
"""

from __future__ import annotations

import asyncio
import logging
from collections.abc import Callable
from dataclasses import dataclass, field
from enum import Enum, auto

from l2bot.bot.controller import L2Control
from l2bot.models.game_objects import (
    L2Char,
    L2Drop,
    L2Item,
    L2Npc,
    L2Skill,
)
from l2bot.models.world import GameWorld
from l2bot.protocol.game_client import GameClient, GameServerOpcode
from l2bot.protocol.login_client import LoginClient
from l2bot.protocol.packet import PacketReader

logger = logging.getLogger(__name__)


class BotState(Enum):
    DISCONNECTED = auto()
    LOGGING_IN = auto()
    SERVER_SELECT = auto()
    CHAR_SELECT = auto()
    IN_GAME = auto()
    RUNNING = auto()
    PAUSED = auto()


@dataclass
class BotConfig:
    login_host: str = "127.0.0.1"
    login_port: int = 2106
    username: str = ""
    password: str = ""
    server_id: int = 1
    char_index: int = 0
    game_host: str = ""
    game_port: int = 7777
    auto_target: bool = True
    auto_attack: bool = True
    auto_pickup: bool = True
    auto_soulshot: bool = False
    soulshot_id: int = 0
    target_range: int = 2000
    target_z_limit: int = 300
    pickup_range: int = 250
    pickup_z_limit: int = 150
    hp_potion_percent: int = 50
    hp_potion_id: int = 1539  # Greater Healing Potion
    mp_potion_percent: int = 30
    mp_potion_id: int = 728  # Mana Potion
    combat_skills: list[int] = field(default_factory=list)
    buff_skills: list[int] = field(default_factory=list)
    return_to_spot: bool = True
    spot_x: int = 0
    spot_y: int = 0
    spot_z: int = 0
    spot_range: int = 2000


EventCallback = Callable[..., None]


class BotEngine:
    """Main bot engine - manages connection, world state, and bot behavior."""

    def __init__(self, config: BotConfig | None = None) -> None:
        self.config = config or BotConfig()
        self.world = GameWorld()
        self.control = L2Control(self)
        self.game_client: GameClient | None = None
        self._login_client: LoginClient | None = None
        self._state = BotState.DISCONNECTED
        self._tasks: list[asyncio.Task] = []
        self._event_handlers: dict[str, list[EventCallback]] = {}

    @property
    def state(self) -> BotState:
        return self._state

    def on(self, event: str, callback: EventCallback) -> None:
        if event not in self._event_handlers:
            self._event_handlers[event] = []
        self._event_handlers[event].append(callback)

    def emit(self, event: str, *args, **kwargs) -> None:
        for handler in self._event_handlers.get(event, []):
            try:
                handler(*args, **kwargs)
            except Exception:
                logger.exception("Event handler error for '%s'", event)

    async def login(self) -> bool:
        """Perform login server authentication."""
        self._state = BotState.LOGGING_IN
        self._login_client = LoginClient(self.config.login_host, self.config.login_port)
        result = await self._login_client.authenticate(
            self.config.username, self.config.password
        )
        if not result.success:
            logger.error("Login failed: %s", result.error)
            self._state = BotState.DISCONNECTED
            self.emit("login_failed", result.error)
            return False

        self.emit("login_success", result.servers)
        logger.info("Login OK, %d servers available", len(result.servers))

        # Select server
        self._state = BotState.SERVER_SELECT
        result = await self._login_client.select_server(self.config.server_id)
        if result.error:
            logger.error("Server select failed: %s", result.error)
            self._state = BotState.DISCONNECTED
            return False

        # Determine game server address
        if self.config.game_host:
            host = self.config.game_host
            port = self.config.game_port
        elif result.servers:
            srv = next(
                (s for s in result.servers if s.server_id == self.config.server_id),
                result.servers[0],
            )
            host = srv.host
            port = srv.port
        else:
            logger.error("No game server info available")
            return False

        await self._login_client.close()

        # Connect to game server
        self.game_client = GameClient(host, port)
        self.game_client.set_session_keys(
            result.login_ok1, result.login_ok2, result.play_ok1, result.play_ok2
        )
        self._register_packet_handlers()
        await self.game_client.start()

        self._state = BotState.CHAR_SELECT
        self.emit("char_select", self.game_client.characters)
        return True

    async def select_character(self, index: int | None = None) -> bool:
        """Select character and enter game world."""
        if self.game_client is None:
            return False
        idx = index if index is not None else self.config.char_index
        char = await self.game_client.select_character(idx)
        if char is None:
            return False

        self.world.me.name = char.name
        self.world.me.object_id = char.char_id
        self.world.me.class_id = char.class_id
        self.world.me.race = char.race
        self.world.me.sex = char.sex
        self.world.me.x = char.x
        self.world.me.y = char.y
        self.world.me.z = char.z

        await self.game_client.enter_world()
        self._state = BotState.IN_GAME
        self.emit("enter_world")
        return True

    async def start_bot(self) -> None:
        """Start the bot behavior loops and packet processing."""
        if self.game_client is None:
            return
        self._state = BotState.RUNNING

        # Save spot
        if self.config.return_to_spot and self.config.spot_x == 0:
            self.config.spot_x = self.world.me.x
            self.config.spot_y = self.world.me.y
            self.config.spot_z = self.world.me.z

        # Start packet reading loop
        packet_task = asyncio.create_task(self.game_client.start_packet_loop())
        self._tasks.append(packet_task)

        # Start bot logic loop
        bot_task = asyncio.create_task(self._bot_loop())
        self._tasks.append(bot_task)

        self.emit("bot_started")
        await asyncio.gather(*self._tasks, return_exceptions=True)

    async def stop_bot(self) -> None:
        """Stop all bot activities."""
        self._state = BotState.PAUSED
        for task in self._tasks:
            task.cancel()
        self._tasks.clear()
        self.emit("bot_stopped")

    async def disconnect(self) -> None:
        """Disconnect from game server."""
        await self.stop_bot()
        if self.game_client:
            await self.game_client.send_logout()
            await self.game_client.close()
            self.game_client = None
        self._state = BotState.DISCONNECTED
        self.world.reset()
        self.emit("disconnected")

    async def _bot_loop(self) -> None:
        """Main bot behavior loop."""
        while self._state == BotState.RUNNING:
            try:
                if self.world.me.dead:
                    await self._handle_death()
                    continue

                await self._check_potions()

                if self.config.auto_pickup:
                    picked = await self.control.pickup(range_val=self.config.pickup_range)
                    if picked > 0:
                        continue

                if self.config.auto_target and self.world.target is None:
                    await self.control.auto_target(
                        range_val=self.config.target_range,
                        z_limit=self.config.target_z_limit,
                    )

                if self.world.target is not None and not self.world.target.dead:
                    if self.config.combat_skills:
                        for skill_id in self.config.combat_skills:
                            skill = self.world.get_skill_by_id(skill_id)
                            if skill and skill.ready:
                                await self.control.use_skill(skill_id=skill_id)
                                await asyncio.sleep(0.5)
                                break
                    if self.config.auto_attack:
                        await self.control.attack(pause_time=1000)
                elif self.world.target is not None and self.world.target.dead:
                    await self.control.cancel_target()

                if self.config.return_to_spot and self.config.spot_x != 0:
                    dist = self.world.me.dist_to(
                        self.config.spot_x, self.config.spot_y, self.config.spot_z
                    )
                    if dist > self.config.spot_range:
                        await self.control.move_to(
                            self.config.spot_x, self.config.spot_y, self.config.spot_z
                        )

                await asyncio.sleep(0.5)
            except asyncio.CancelledError:
                break
            except Exception:
                logger.exception("Error in bot loop")
                await asyncio.sleep(1)

    async def _handle_death(self) -> None:
        logger.info("Character is dead, resurrecting...")
        self.emit("death")
        await asyncio.sleep(3)
        await self.control.go_home()
        await asyncio.sleep(10)

    async def _check_potions(self) -> None:
        me = self.world.me
        if me.hp < self.config.hp_potion_percent and self.config.hp_potion_id:
            await self.control.use_item(item_id=self.config.hp_potion_id)
        if me.mp < self.config.mp_potion_percent and self.config.mp_potion_id:
            await self.control.use_item(item_id=self.config.mp_potion_id)

    def _register_packet_handlers(self) -> None:
        """Register handlers for incoming game packets."""
        if self.game_client is None:
            return
        gc = self.game_client
        gc.register_handler(GameServerOpcode.USER_INFO, self._on_user_info)
        gc.register_handler(GameServerOpcode.CHAR_INFO, self._on_char_info)
        gc.register_handler(GameServerOpcode.NPC_INFO, self._on_npc_info)
        gc.register_handler(GameServerOpcode.STATUS_UPDATE, self._on_status_update)
        gc.register_handler(GameServerOpcode.MOVE_TO_LOCATION, self._on_move_to_location)
        gc.register_handler(GameServerOpcode.STOP_MOVE, self._on_stop_move)
        gc.register_handler(GameServerOpcode.DIE, self._on_die)
        gc.register_handler(GameServerOpcode.REVIVE, self._on_revive)
        gc.register_handler(GameServerOpcode.TARGET_SELECTED, self._on_target_selected)
        gc.register_handler(GameServerOpcode.TARGET_UNSELECTED, self._on_target_unselected)
        gc.register_handler(GameServerOpcode.DELETE_OBJECT, self._on_delete_object)
        gc.register_handler(GameServerOpcode.ITEM_LIST, self._on_item_list)
        gc.register_handler(GameServerOpcode.SKILL_LIST, self._on_skill_list)
        gc.register_handler(GameServerOpcode.SAY2, self._on_say2)
        gc.register_handler(GameServerOpcode.SYSTEM_MESSAGE, self._on_system_message)
        gc.register_handler(GameServerOpcode.DROP_ITEM, self._on_drop_item)

    def _on_user_info(self, reader: PacketReader) -> None:
        me = self.world.me
        me.x = reader.read_signed_dword()
        me.y = reader.read_signed_dword()
        me.z = reader.read_signed_dword()
        me.heading = reader.read_dword()
        me.object_id = reader.read_dword()
        me.name = reader.read_string()
        me.race = reader.read_dword()
        me.sex = reader.read_dword()
        me.class_id = reader.read_dword()
        me.level = reader.read_dword()
        me.exp = reader.read_qword()
        # Additional fields skipped for brevity
        self.emit("user_info", me)

    def _on_char_info(self, reader: PacketReader) -> None:
        x = reader.read_signed_dword()
        y = reader.read_signed_dword()
        z = reader.read_signed_dword()
        heading = reader.read_dword()
        oid = reader.read_dword()
        name = reader.read_string()

        char = self.world.chars.get(oid)
        if char is None:
            char = L2Char(object_id=oid, name=name)
            self.world.chars.add(oid, char)
        char.x = x
        char.y = y
        char.z = z
        char.heading = heading
        char.name = name
        self.emit("char_info", char)

    def _on_npc_info(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        npc_id = reader.read_dword()

        npc = self.world.npcs.get(oid)
        if npc is None:
            npc = L2Npc(object_id=oid, npc_id=npc_id)
            self.world.npcs.add(oid, npc)
        npc.npc_id = npc_id
        npc.is_attackable = reader.read_dword() == 1
        npc.x = reader.read_signed_dword()
        npc.y = reader.read_signed_dword()
        npc.z = reader.read_signed_dword()
        self.emit("npc_info", npc)

    def _on_status_update(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        count = reader.read_dword()
        live = self.world.find_live(oid)
        if live is None:
            return
        for _ in range(count):
            attr_id = reader.read_dword()
            attr_val = reader.read_dword()
            if attr_id == 0x09:  # CUR_HP
                live.cur_hp = float(attr_val)
            elif attr_id == 0x0A:  # MAX_HP
                live.max_hp = float(attr_val)
            elif attr_id == 0x0B:  # CUR_MP
                live.cur_mp = float(attr_val)
            elif attr_id == 0x0C:  # MAX_MP
                live.max_mp = float(attr_val)
            elif attr_id == 0x21:  # CUR_CP
                if hasattr(live, "cur_cp"):
                    live.cur_cp = float(attr_val)
            elif attr_id == 0x22:  # MAX_CP
                if hasattr(live, "max_cp"):
                    live.max_cp = float(attr_val)
        self.emit("status_update", live)

    def _on_move_to_location(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        reader.read_signed_dword()
        reader.read_signed_dword()
        reader.read_signed_dword()
        src_x = reader.read_signed_dword()
        src_y = reader.read_signed_dword()
        src_z = reader.read_signed_dword()
        obj = self.world.find_object(oid)
        if obj:
            obj.x = src_x
            obj.y = src_y
            obj.z = src_z

    def _on_stop_move(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        x = reader.read_signed_dword()
        y = reader.read_signed_dword()
        z = reader.read_signed_dword()
        obj = self.world.find_object(oid)
        if obj:
            obj.x = x
            obj.y = y
            obj.z = z

    def _on_die(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        live = self.world.find_live(oid)
        if live:
            live.is_dead = True
            live.cur_hp = 0
        if oid == self.world.me.object_id:
            self.world.me.is_dead = True
            self.emit("death")

    def _on_revive(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        live = self.world.find_live(oid)
        if live:
            live.is_dead = False

    def _on_target_selected(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        target_oid = reader.read_dword()
        if oid == self.world.me.object_id:
            self.world.target = self.world.find_live(target_oid)
            self.emit("target_selected", self.world.target)

    def _on_target_unselected(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        if oid == self.world.me.object_id:
            self.world.target = None
            self.emit("target_unselected")

    def _on_delete_object(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        self.world.delete_object(oid)

    def _on_item_list(self, reader: PacketReader) -> None:
        count = reader.read_word()
        self.world.inventory.clear()
        for _ in range(count):
            item = L2Item()
            reader.skip(2)  # type
            item.object_id = reader.read_dword()
            item.item_id = reader.read_dword()
            reader.skip(4)  # slot
            item.count = reader.read_qword()
            reader.skip(2)  # item type 2
            reader.skip(2)  # custom type 1
            item.is_equipped = reader.read_word() != 0
            item.body_part = reader.read_dword()
            item.enchant_level = reader.read_word()
            reader.skip(2)  # custom type 2
            self.world.inventory.add(item.object_id, item)
        self.emit("item_list")

    def _on_skill_list(self, reader: PacketReader) -> None:
        count = reader.read_dword()
        self.world.skills.clear()
        for _ in range(count):
            skill = L2Skill()
            skill.is_passive = reader.read_dword() == 1
            skill.level = reader.read_dword()
            skill.skill_id = reader.read_dword()
            reader.skip(1)  # disabled
            reader.skip(1)  # enchantable
            self.world.skills.add(skill.skill_id, skill)
        self.emit("skill_list")

    def _on_say2(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        chat_type = reader.read_dword()
        char_name = reader.read_string()
        message = reader.read_string()
        self.emit("chat", oid, chat_type, char_name, message)
        logger.info("[Chat:%d] %s: %s", chat_type, char_name, message)

    def _on_system_message(self, reader: PacketReader) -> None:
        msg_id = reader.read_dword()
        self.emit("system_message", msg_id)

    def _on_drop_item(self, reader: PacketReader) -> None:
        oid = reader.read_dword()
        item_id = reader.read_dword()
        x = reader.read_signed_dword()
        y = reader.read_signed_dword()
        z = reader.read_signed_dword()
        count = reader.read_dword()
        drop = L2Drop(
            object_id=oid, item_id=item_id,
            x=x, y=y, z=z, count=count,
        )
        self.world.drops.add(oid, drop)
        self.emit("drop_item", drop)
