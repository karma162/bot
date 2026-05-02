"""Game world object models - mirroring the Adrenaline Bot API class hierarchy.

Hierarchy:
  L2Object -> L2Spawn -> L2Live -> L2Char (players)
                                -> L2Npc  (NPCs/mobs/pets)
  L2Object -> L2Item (inventory items)
  L2Object -> L2Drop (items on ground)
  L2Object -> L2StaticObject (doors, signs)
  L2Buff (active effects)
  L2Skill (character skills)
  L2Party (party info)
"""

from __future__ import annotations

import math
import time
from dataclasses import dataclass, field
from enum import IntEnum


class L2Race(IntEnum):
    HUMAN = 0
    ELF = 1
    DARK_ELF = 2
    ORC = 3
    DWARF = 4
    KAMAEL = 5


class ChatType(IntEnum):
    ALL = 0
    SHOUT = 1
    TELL = 2
    PARTY = 3
    CLAN = 4
    GM = 5
    PETITION_PLAYER = 6
    PETITION_GM = 7
    TRADE = 8
    ALLIANCE = 9
    ANNOUNCEMENT = 10
    BOAT = 11
    L2FRIEND = 12
    MSNCHAT = 13
    PARTY_ROOM = 14
    COMMANDER = 15
    INNER_PARTYMASTER = 16
    HERO = 17
    CRITICAL_ANNOUNCE = 18
    SCREEN_ANNOUNCE = 19
    BATTLEFIELD = 20
    MPCC_ROOM = 21


class RestartType(IntEnum):
    TOWN = 0
    CLAN_HALL = 1
    CASTLE = 2
    FORTRESS = 3
    SIEGE_HQ = 4
    FIXED = 5


class ItemGrade(IntEnum):
    NONE = 0
    D = 1
    C = 2
    B = 3
    A = 4
    S = 5
    S80 = 6
    S84 = 7
    R = 8
    R95 = 9
    R99 = 10


class StoreType(IntEnum):
    NONE = 0
    SELL = 1
    SELL_MANAGE = 2
    BUY = 3
    BUY_MANAGE = 4
    MANUFACTURE = 5
    PACKAGE_SELL = 8
    SELL_BUFF = 10


@dataclass
class L2Object:
    """Base class for all game objects."""

    object_id: int = 0
    name: str = ""

    @property
    def oid(self) -> int:
        return self.object_id


@dataclass
class L2Spawn(L2Object):
    """Game object with world coordinates."""

    x: int = 0
    y: int = 0
    z: int = 0
    heading: int = 0
    spawn_time: float = 0.0

    def dist_to(self, x: int = 0, y: int = 0, z: int = 0, obj: L2Spawn | None = None) -> float:
        if obj is not None:
            x, y, z = obj.x, obj.y, obj.z
        dx = self.x - x
        dy = self.y - y
        dz = self.z - z
        return math.sqrt(dx * dx + dy * dy + dz * dz)

    def dist_to_2d(self, x: int = 0, y: int = 0, obj: L2Spawn | None = None) -> float:
        if obj is not None:
            x, y = obj.x, obj.y
        dx = self.x - x
        dy = self.y - y
        return math.sqrt(dx * dx + dy * dy)

    def in_range(
        self, x: int, y: int, z: int, range_val: int, z_limit: int = 250
    ) -> bool:
        return self.dist_to_2d(x, y) <= range_val and abs(self.z - z) <= z_limit

    def in_zone(self) -> bool:
        # Would check against configured bot zones
        return True


@dataclass
class L2Buff:
    """Active buff/effect on a character."""

    skill_id: int = 0
    level: int = 0
    duration: int = 0  # remaining seconds
    name: str = ""

    @property
    def id(self) -> int:
        return self.skill_id

    @property
    def remaining(self) -> int:
        return self.duration


@dataclass
class L2Live(L2Spawn):
    """Base class for living game objects (players, NPCs)."""

    level: int = 0
    exp: int = 0
    sp: int = 0
    cur_hp: float = 0.0
    max_hp: float = 0.0
    cur_mp: float = 0.0
    max_mp: float = 0.0
    speed: int = 0
    atk_spd: int = 0
    cast_spd: int = 0
    p_atk: int = 0
    m_atk: int = 0
    p_def: int = 0
    m_def: int = 0
    karma: int = 0
    pvp_flag: int = 0
    title: str = ""
    is_dead: bool = False
    is_sitting: bool = False
    is_running: bool = True
    target_oid: int = 0
    abnormal_effects: int = 0
    buffs: list[L2Buff] = field(default_factory=list)
    enchant_effect: int = 0

    @property
    def hp(self) -> int:
        """HP percentage."""
        if self.max_hp == 0:
            return 0
        return int(self.cur_hp * 100 / self.max_hp)

    @property
    def mp(self) -> int:
        """MP percentage."""
        if self.max_mp == 0:
            return 0
        return int(self.cur_mp * 100 / self.max_mp)

    @property
    def dead(self) -> bool:
        return self.is_dead or self.cur_hp <= 0

    def has_buff(self, skill_id: int) -> bool:
        return any(b.skill_id == skill_id for b in self.buffs)

    def get_buff(self, skill_id: int) -> L2Buff | None:
        for b in self.buffs:
            if b.skill_id == skill_id:
                return b
        return None

    def buff_count(self) -> int:
        return len(self.buffs)


@dataclass
class L2Char(L2Live):
    """Player character."""

    race: int = 0
    sex: int = 0
    class_id: int = 0
    main_class: int = 0
    cur_cp: float = 0.0
    max_cp: float = 0.0
    is_hero: bool = False
    is_noble: bool = False
    clan_id: int = 0
    ally_id: int = 0
    clan_name: str = ""
    ally_name: str = ""
    recommendations: int = 0
    is_premium: bool = False
    store_type: int = StoreType.NONE
    mount_type: int = 0
    cubic_count: int = 0
    private_store_msg: str = ""

    @property
    def cp(self) -> int:
        """CP percentage."""
        if self.max_cp == 0:
            return 0
        return int(self.cur_cp * 100 / self.max_cp)


@dataclass
class L2Npc(L2Live):
    """NPC / mob / pet."""

    npc_id: int = 0
    is_pet: bool = False
    pet_type: int = 0  # 1=summon, 2=pet
    is_attackable: bool = False
    is_aggressive: bool = False
    spoil_state: int = 0
    owner_oid: int = 0


@dataclass
class L2Skill:
    """Character skill."""

    skill_id: int = 0
    name: str = ""
    level: int = 0
    is_passive: bool = False
    is_disabled: bool = False
    is_aura: bool = False
    range: int = -1
    is_enchanted: bool = False
    reuse_delay: int = 0
    last_used: float = 0.0
    mp_cost: int = 0
    hp_cost: int = 0

    @property
    def id(self) -> int:
        return self.skill_id

    @property
    def on_cooldown(self) -> bool:
        if self.reuse_delay <= 0:
            return False
        return (time.time() - self.last_used) < (self.reuse_delay / 1000.0)

    @property
    def ready(self) -> bool:
        return not self.is_disabled and not self.is_passive and not self.on_cooldown


@dataclass
class L2Item(L2Object):
    """Inventory item."""

    item_id: int = 0
    count: int = 0
    item_type: int = 0
    body_part: int = 0
    grade: int = ItemGrade.NONE
    enchant_level: int = 0
    is_equipped: bool = False
    is_augmented: bool = False
    augment_id: int = 0
    mana: int = -1
    time_remaining: int = -1
    is_tradeable: bool = True
    is_dropable: bool = True
    is_destroyable: bool = True
    weight: int = 0

    @property
    def id(self) -> int:
        return self.item_id

    @property
    def enchant(self) -> int:
        return self.enchant_level

    @property
    def equipped(self) -> bool:
        return self.is_equipped


@dataclass
class L2Drop(L2Spawn):
    """Item lying on the ground."""

    item_id: int = 0
    count: int = 0
    is_stackable: bool = False
    owner_oid: int = 0

    @property
    def id(self) -> int:
        return self.item_id


@dataclass
class L2StaticObject(L2Spawn):
    """Static world object (doors, signs, etc.)."""

    static_object_id: int = 0
    mesh_index: int = 0
    is_targetable: bool = False
    is_closed: bool = False
    is_enemy: bool = False
    cur_hp: int = 0
    max_hp: int = 0
    is_show_hp: bool = False
    damage_grade: int = 0

    @property
    def id(self) -> int:
        return self.static_object_id


@dataclass
class L2PartyMember:
    """Party member info."""

    object_id: int = 0
    name: str = ""
    class_id: int = 0
    level: int = 0
    cur_hp: float = 0.0
    max_hp: float = 0.0
    cur_mp: float = 0.0
    max_mp: float = 0.0
    cur_cp: float = 0.0
    max_cp: float = 0.0
    x: int = 0
    y: int = 0
    z: int = 0


@dataclass
class L2Party:
    """Party information."""

    leader_oid: int = 0
    loot_type: int = 0
    members: list[L2PartyMember] = field(default_factory=list)

    @property
    def size(self) -> int:
        return len(self.members)

    @property
    def leader(self) -> L2PartyMember | None:
        for m in self.members:
            if m.object_id == self.leader_oid:
                return m
        return None

    def get_member(self, name: str) -> L2PartyMember | None:
        for m in self.members:
            if m.name == name:
                return m
        return None
