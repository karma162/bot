"""L2Control - Main bot controller mirroring the Adrenaline Bot TL2Control API.

Provides high-level methods for:
- Movement (move_to, move_to_target, unstuck, go_home, teleport)
- Actions (attack, pickup, sit, stand)
- Targeting (set_target, auto_target, find_enemy, cancel_target)
- Skills (use_skill, stop_casting, dispel)
- Items (use_item, destroy_item, drop_item)
- NPC interaction (npc_dialog, buy_item, sell_item)
- Social (say, party invite)
- Auto features (auto_soulshot)
"""

from __future__ import annotations

import asyncio
import logging
import time
from typing import TYPE_CHECKING

from l2bot.models.game_objects import (
    ChatType,
    L2Drop,
    L2Item,
    L2Live,
    L2Npc,
    L2Spawn,
    RestartType,
)

if TYPE_CHECKING:
    from l2bot.bot.engine import BotEngine

logger = logging.getLogger(__name__)


class L2Control:
    """High-level bot controller - equivalent to Adrenaline's TL2Control."""

    def __init__(self, engine: BotEngine) -> None:
        self._engine = engine

    @property
    def _client(self):
        return self._engine.game_client

    @property
    def _world(self):
        return self._engine.world

    # ── Movement ──

    async def move_to(
        self,
        x: int,
        y: int,
        z: int,
        timeout: int = 8000,
    ) -> bool:
        await self._client.send_move_to(x, y, z)
        start = time.time()
        while time.time() - start < timeout / 1000:
            dist = self._world.me.dist_to(x, y, z)
            if dist < 50:
                return True
            await asyncio.sleep(0.5)
        return False

    async def move_to_obj(self, obj: L2Spawn, delta: int = 0) -> bool:
        target_x = obj.x + (delta if delta else 0)
        return await self.move_to(target_x, obj.y, obj.z)

    async def dmove_to(self, x: int, y: int, z: int) -> bool:
        await self._client.send_move_to(x, y, z)
        return True

    async def move_to_target(self, delta: int = -100) -> bool:
        if self._world.target is None:
            return False
        target = self._world.target
        return await self.move_to_obj(target, delta)

    async def unstuck(self) -> bool:
        await self._client.send_bypass("_unstuck")
        await asyncio.sleep(5)
        return True

    async def go_home(self, res_type: RestartType = RestartType.TOWN) -> bool:
        await self._client.send_restart()
        return True

    async def teleport(self, location_id: int) -> bool:
        await self._client.send_bypass(f"_teleport {location_id}")
        return True

    # ── Actions ──

    async def attack(self, pause_time: int = 2000, force: bool = False) -> bool:
        if self._world.target is None:
            return False
        await self._client.send_attack(self._world.target.object_id, shift=force)
        if pause_time > 0:
            await asyncio.sleep(pause_time / 1000)
        return True

    async def pickup(
        self,
        item: L2Drop | None = None,
        range_val: int = 250,
        z_limit: int = 150,
        own_only: bool = False,
    ) -> int:
        if item:
            await self._client.send_pickup(item.object_id, item.x, item.y, item.z)
            return 1
        count = 0
        while True:
            drop = self._world.get_nearest_drop(range_val, z_limit, own_only)
            if drop is None:
                break
            await self._client.send_pickup(drop.object_id, drop.x, drop.y, drop.z)
            await asyncio.sleep(0.3)
            count += 1
        return count

    async def stand(self) -> bool:
        if not self._world.me.is_sitting:
            return True
        await self._client.send_bypass("_stand")
        self._world.me.is_sitting = False
        return True

    async def sit(self) -> bool:
        if self._world.me.is_sitting:
            return True
        await self._client.send_bypass("_sit")
        self._world.me.is_sitting = True
        return True

    async def use_action(self, action_id: int, force: bool = False) -> bool:
        await self._client.send_bypass(f"_action {action_id}")
        return True

    # ── Targeting ──

    async def set_target(
        self,
        name: str | None = None,
        obj_id: int | None = None,
        obj: L2Live | None = None,
    ) -> bool:
        if obj is not None:
            target_oid = obj.object_id
        elif obj_id is not None:
            target_oid = obj_id
        elif name is not None:
            found = self._world.chars.find_by_name(name)
            if found is None:
                found = self._world.npcs.find_by_name(name)
            if found is None:
                return False
            target_oid = found.object_id
        else:
            return False

        await self._client.send_target(target_oid)
        self._world.target = self._world.find_live(target_oid)
        return True

    async def cancel_target(self) -> bool:
        await self._client.send_cancel_target()
        self._world.target = None
        return True

    async def auto_target(
        self,
        range_val: int = 2000,
        z_limit: int = 300,
        not_busy: bool = True,
    ) -> bool:
        npc = self._world.get_nearest_npc(range_val, z_limit)
        if npc is None:
            return False
        return await self.set_target(obj=npc)

    async def find_enemy(
        self,
        obj: L2Live | None = None,
        range_val: int = 2000,
        z_limit: int = 300,
    ) -> L2Live | None:
        ref = obj or self._world.me
        best: L2Live | None = None
        best_dist = float("inf")
        for npc in self._world.npcs:
            if npc.dead or not npc.is_attackable:
                continue
            if npc.target_oid != ref.object_id:
                continue
            dist = ref.dist_to(obj=npc)
            if dist <= range_val and abs(ref.z - npc.z) <= z_limit:
                if dist < best_dist:
                    best_dist = dist
                    best = npc
        return best

    async def assist(self, name: str) -> bool:
        target = self._world.chars.find_by_name(name)
        if target is None:
            return False
        if target.target_oid == 0:
            return False
        return await self.set_target(obj_id=target.target_oid)

    def ignore(self, obj: L2Spawn) -> None:
        self._world.ignore(obj.object_id)

    def clear_ignore(self) -> None:
        self._world.clear_ignore()

    def is_busy(self, npc: L2Npc) -> bool:
        return npc.target_oid != 0 and npc.target_oid != self._world.me.object_id

    # ── Skills ──

    async def use_skill(
        self,
        skill_id: int | None = None,
        name: str | None = None,
        force: bool = False,
        shift: bool = False,
    ) -> bool:
        if skill_id is None and name is not None:
            skill = self._world.get_skill_by_name(name)
            if skill is None:
                return False
            skill_id = skill.skill_id

        if skill_id is None:
            return False

        skill = self._world.get_skill_by_id(skill_id)
        if skill and skill.on_cooldown:
            return False

        await self._client.send_use_skill(skill_id, ctrl=force, shift=shift)
        if skill:
            skill.last_used = time.time()
        return True

    async def stop_casting(self) -> bool:
        await self._client.send_move_to(self._world.me.x, self._world.me.y, self._world.me.z)
        return True

    async def dispel(self, skill_id: int | None = None, name: str | None = None) -> bool:
        if skill_id is None and name is not None:
            buff = None
            for b in self._world.me.buffs:
                if b.name == name:
                    buff = b
                    break
            if buff is None:
                return False
            skill_id = buff.skill_id
        if skill_id is None:
            return False
        await self._client.send_bypass(f"_dispel {skill_id}")
        return True

    # ── Items ──

    async def use_item(
        self,
        item_id: int | None = None,
        name: str | None = None,
        item: L2Item | None = None,
        force: bool = False,
    ) -> bool:
        if item is not None:
            await self._client.send_use_item(item.object_id, force)
            return True
        if item_id is not None:
            found = self._world.get_item_by_id(item_id)
        elif name is not None:
            found = self._world.get_item_by_name(name)
        else:
            return False

        if found is None:
            return False
        await self._client.send_use_item(found.object_id, force)
        return True

    async def destroy_item(
        self,
        item_id: int | None = None,
        name: str | None = None,
        count: int = 1,
    ) -> bool:
        await self._client.send_bypass(f"_destroy {item_id or 0} {count}")
        return True

    async def drop_item(
        self,
        item_id: int,
        count: int,
        x: int,
        y: int,
        z: int,
    ) -> bool:
        await self._client.send_bypass(f"_drop {item_id} {count} {x} {y} {z}")
        return True

    async def auto_soulshot(self, item_id: int, enable: bool = True) -> bool:
        await self._client.send_bypass(f"_soulshot {item_id} {'1' if enable else '0'}")
        return True

    # ── NPC Interaction ──

    async def npc_dialog(self, obj: L2Npc | None = None) -> bool:
        target = obj or self._world.target
        if target is None:
            return False
        await self._client.send_target(target.object_id)
        await asyncio.sleep(0.5)
        await self._client.send_target(target.object_id)
        return True

    async def npc_exchange(self, index: int) -> bool:
        await self._client.send_bypass(f"_exchange {index}")
        return True

    async def buy_item(self, item_id: int, count: int = 1) -> bool:
        await self._client.send_bypass(f"_buy {item_id} {count}")
        return True

    async def sell_item(self, item_oid: int, count: int = 1) -> bool:
        await self._client.send_bypass(f"_sell {item_oid} {count}")
        return True

    # ── Social ──

    async def say(self, text: str, chat_type: ChatType = ChatType.ALL) -> bool:
        await self._client.send_say(text, int(chat_type))
        return True

    async def party_invite(self, name: str) -> bool:
        await self._client.send_bypass(f"_invite {name}")
        return True

    async def party_leave(self) -> bool:
        await self._client.send_bypass("_leave")
        return True

    # ── Utility ──

    async def delay(self, ms: int) -> None:
        await asyncio.sleep(ms / 1000)
