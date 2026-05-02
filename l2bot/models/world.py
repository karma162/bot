"""Game world state - maintains all visible objects."""

from __future__ import annotations

import logging
import threading
from collections.abc import Iterator
from typing import Generic, TypeVar

from l2bot.models.game_objects import (
    L2Char,
    L2Drop,
    L2Item,
    L2Live,
    L2Npc,
    L2Party,
    L2Skill,
    L2Spawn,
    L2StaticObject,
)

logger = logging.getLogger(__name__)


T = TypeVar("T")


class ObjectList(Generic[T]):
    """Thread-safe list of game objects indexed by object_id."""

    def __init__(self) -> None:
        self._items: dict[int, T] = {}
        self._lock = threading.RLock()

    def add(self, obj_id: int, obj: T) -> None:
        with self._lock:
            self._items[obj_id] = obj

    def remove(self, obj_id: int) -> T | None:
        with self._lock:
            return self._items.pop(obj_id, None)

    def get(self, obj_id: int) -> T | None:
        with self._lock:
            return self._items.get(obj_id)

    def clear(self) -> None:
        with self._lock:
            self._items.clear()

    def __len__(self) -> int:
        with self._lock:
            return len(self._items)

    def __iter__(self) -> Iterator[T]:
        with self._lock:
            return iter(list(self._items.values()))

    def __contains__(self, obj_id: int) -> bool:
        with self._lock:
            return obj_id in self._items

    def values(self) -> list[T]:
        with self._lock:
            return list(self._items.values())

    def find_by_name(self, name: str) -> T | None:
        with self._lock:
            for obj in self._items.values():
                if hasattr(obj, "name") and getattr(obj, "name") == name:
                    return obj
            return None


class GameWorld:
    """Holds the complete game world state visible to the bot."""

    def __init__(self) -> None:
        self.me: L2Char = L2Char()
        self.target: L2Live | None = None
        self.chars: ObjectList[L2Char] = ObjectList()
        self.npcs: ObjectList[L2Npc] = ObjectList()
        self.drops: ObjectList[L2Drop] = ObjectList()
        self.static_objects: ObjectList[L2StaticObject] = ObjectList()
        self.inventory: ObjectList[L2Item] = ObjectList()
        self.skills: ObjectList[L2Skill] = ObjectList()
        self.party: L2Party = L2Party()
        self._ignore_list: set[int] = set()

    def delete_object(self, obj_id: int) -> None:
        """Remove an object from all lists."""
        self.chars.remove(obj_id)
        self.npcs.remove(obj_id)
        self.drops.remove(obj_id)
        self.static_objects.remove(obj_id)

    def find_object(self, obj_id: int) -> L2Spawn | None:
        """Find any object by OID across all lists."""
        if self.me.object_id == obj_id:
            return self.me
        obj = self.chars.get(obj_id)
        if obj:
            return obj
        obj = self.npcs.get(obj_id)
        if obj:
            return obj
        obj = self.drops.get(obj_id)
        if obj:
            return obj
        obj = self.static_objects.get(obj_id)
        if obj:
            return obj
        return None

    def find_live(self, obj_id: int) -> L2Live | None:
        """Find a living object by OID."""
        if self.me.object_id == obj_id:
            return self.me
        char = self.chars.get(obj_id)
        if char:
            return char
        npc = self.npcs.get(obj_id)
        if npc:
            return npc
        return None

    def get_nearest_npc(
        self,
        range_val: int = 2000,
        z_limit: int = 300,
        attackable_only: bool = True,
        not_dead: bool = True,
    ) -> L2Npc | None:
        """Find the nearest NPC within range."""
        best: L2Npc | None = None
        best_dist = float("inf")
        for npc in self.npcs:
            if npc.object_id in self._ignore_list:
                continue
            if not_dead and npc.dead:
                continue
            if attackable_only and not npc.is_attackable:
                continue
            dist = self.me.dist_to(obj=npc)
            if dist > range_val:
                continue
            if abs(self.me.z - npc.z) > z_limit:
                continue
            if dist < best_dist:
                best_dist = dist
                best = npc
        return best

    def get_nearest_drop(
        self,
        range_val: int = 250,
        z_limit: int = 150,
        own_only: bool = False,
    ) -> L2Drop | None:
        """Find nearest drop item within range."""
        best: L2Drop | None = None
        best_dist = float("inf")
        for drop in self.drops:
            if drop.object_id in self._ignore_list:
                continue
            if own_only and drop.owner_oid != 0 and drop.owner_oid != self.me.object_id:
                continue
            dist = self.me.dist_to(obj=drop)
            if dist > range_val:
                continue
            if abs(self.me.z - drop.z) > z_limit:
                continue
            if dist < best_dist:
                best_dist = dist
                best = drop
        return best

    def get_nearest_player(
        self,
        range_val: int = 2000,
        z_limit: int = 300,
    ) -> L2Char | None:
        """Find nearest player within range."""
        best: L2Char | None = None
        best_dist = float("inf")
        for char in self.chars:
            if char.object_id == self.me.object_id:
                continue
            if char.object_id in self._ignore_list:
                continue
            dist = self.me.dist_to(obj=char)
            if dist > range_val:
                continue
            if abs(self.me.z - char.z) > z_limit:
                continue
            if dist < best_dist:
                best_dist = dist
                best = char
        return best

    def ignore(self, obj_id: int) -> None:
        self._ignore_list.add(obj_id)

    def clear_ignore(self) -> None:
        self._ignore_list.clear()

    def is_ignored(self, obj_id: int) -> bool:
        return obj_id in self._ignore_list

    def get_skill_by_id(self, skill_id: int) -> L2Skill | None:
        return self.skills.get(skill_id)

    def get_skill_by_name(self, name: str) -> L2Skill | None:
        return self.skills.find_by_name(name)

    def get_item_by_id(self, item_id: int) -> L2Item | None:
        for item in self.inventory:
            if item.item_id == item_id:
                return item
        return None

    def get_item_by_name(self, name: str) -> L2Item | None:
        return self.inventory.find_by_name(name)

    def reset(self) -> None:
        """Clear all world state."""
        self.me = L2Char()
        self.target = None
        self.chars.clear()
        self.npcs.clear()
        self.drops.clear()
        self.static_objects.clear()
        self.inventory.clear()
        self.skills.clear()
        self.party = L2Party()
        self._ignore_list.clear()
