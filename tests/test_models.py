"""Tests for game world models."""


from l2bot.models.game_objects import (
    L2Buff,
    L2Char,
    L2Drop,
    L2Item,
    L2Live,
    L2Npc,
    L2Party,
    L2PartyMember,
    L2Skill,
    L2Spawn,
)
from l2bot.models.world import GameWorld


def test_spawn_distance():
    s1 = L2Spawn(x=0, y=0, z=0)
    s2 = L2Spawn(x=3, y=4, z=0)
    assert abs(s1.dist_to(obj=s2) - 5.0) < 0.01


def test_spawn_distance_coords():
    s = L2Spawn(x=100, y=200, z=300)
    dist = s.dist_to(100, 200, 300)
    assert dist == 0.0


def test_spawn_in_range():
    s = L2Spawn(x=0, y=0, z=0)
    assert s.in_range(100, 0, 0, 200) is True
    assert s.in_range(300, 0, 0, 200) is False
    # Z limit
    assert s.in_range(0, 0, 500, 200, z_limit=100) is False


def test_live_hp_percentage():
    live = L2Live(cur_hp=500, max_hp=1000)
    assert live.hp == 50


def test_live_dead():
    live = L2Live(cur_hp=0, max_hp=1000)
    assert live.dead is True

    live2 = L2Live(cur_hp=100, max_hp=1000, is_dead=True)
    assert live2.dead is True


def test_live_buffs():
    live = L2Live()
    live.buffs = [
        L2Buff(skill_id=1204, name="Wind Walk", level=1, duration=60),
        L2Buff(skill_id=1068, name="Might", level=1, duration=120),
    ]
    assert live.has_buff(1204) is True
    assert live.has_buff(9999) is False
    buff = live.get_buff(1068)
    assert buff is not None
    assert buff.name == "Might"
    assert live.buff_count() == 2


def test_char_cp_percentage():
    char = L2Char(cur_cp=300, max_cp=600)
    assert char.cp == 50


def test_skill_cooldown():
    import time
    skill = L2Skill(skill_id=1, reuse_delay=5000, last_used=time.time())
    assert skill.on_cooldown is True
    assert skill.ready is False

    skill2 = L2Skill(skill_id=2, reuse_delay=0)
    assert skill2.on_cooldown is False
    assert skill2.ready is True


def test_skill_passive_not_ready():
    skill = L2Skill(skill_id=1, is_passive=True)
    assert skill.ready is False


def test_item_properties():
    item = L2Item(item_id=57, name="Adena", count=1000, enchant_level=0, is_equipped=False)
    assert item.id == 57
    assert item.enchant == 0
    assert item.equipped is False


def test_world_add_remove():
    world = GameWorld()
    npc = L2Npc(object_id=1001, npc_id=20001, x=100, y=200, z=0)
    world.npcs.add(1001, npc)
    assert len(world.npcs) == 1
    assert world.npcs.get(1001) is npc

    world.npcs.remove(1001)
    assert len(world.npcs) == 0


def test_world_find_object():
    world = GameWorld()
    world.me.object_id = 1
    char = L2Char(object_id=100, name="Player1")
    world.chars.add(100, char)
    npc = L2Npc(object_id=200, npc_id=20001)
    world.npcs.add(200, npc)

    assert world.find_object(1) is world.me
    assert world.find_object(100) is char
    assert world.find_object(200) is npc
    assert world.find_object(999) is None


def test_world_nearest_npc():
    world = GameWorld()
    world.me.x = 0
    world.me.y = 0
    world.me.z = 0

    npc1 = L2Npc(
        object_id=1, npc_id=100, x=100, y=0, z=0,
        is_attackable=True, cur_hp=100, max_hp=100,
    )
    npc2 = L2Npc(
        object_id=2, npc_id=101, x=500, y=0, z=0,
        is_attackable=True, cur_hp=100, max_hp=100,
    )
    npc3 = L2Npc(
        object_id=3, npc_id=102, x=50, y=0, z=0,
        is_attackable=False, cur_hp=100, max_hp=100,
    )
    world.npcs.add(1, npc1)
    world.npcs.add(2, npc2)
    world.npcs.add(3, npc3)

    nearest = world.get_nearest_npc(range_val=2000, attackable_only=True)
    assert nearest is npc1


def test_world_nearest_drop():
    world = GameWorld()
    world.me.x = 0
    world.me.y = 0
    world.me.z = 0

    drop1 = L2Drop(object_id=10, item_id=57, x=200, y=0, z=0, count=1000)
    drop2 = L2Drop(object_id=11, item_id=1539, x=50, y=0, z=0, count=1)
    world.drops.add(10, drop1)
    world.drops.add(11, drop2)

    nearest = world.get_nearest_drop(range_val=250)
    assert nearest is drop2


def test_world_ignore():
    world = GameWorld()
    world.me.x = 0
    world.me.y = 0
    world.me.z = 0

    npc = L2Npc(
        object_id=1, npc_id=100, x=100, y=0, z=0,
        is_attackable=True, cur_hp=100, max_hp=100,
    )
    world.npcs.add(1, npc)

    world.ignore(1)
    assert world.get_nearest_npc(range_val=2000) is None

    world.clear_ignore()
    assert world.get_nearest_npc(range_val=2000) is npc


def test_world_delete_object():
    world = GameWorld()
    npc = L2Npc(object_id=1, npc_id=100)
    char = L2Char(object_id=2, name="Test")
    world.npcs.add(1, npc)
    world.chars.add(2, char)

    world.delete_object(1)
    assert world.npcs.get(1) is None
    assert world.chars.get(2) is char


def test_world_reset():
    world = GameWorld()
    world.me.name = "Test"
    world.npcs.add(1, L2Npc(object_id=1))
    world.chars.add(2, L2Char(object_id=2))
    world.reset()
    assert world.me.name == ""
    assert len(world.npcs) == 0
    assert len(world.chars) == 0


def test_party():
    party = L2Party(leader_oid=1)
    party.members = [
        L2PartyMember(object_id=1, name="Leader"),
        L2PartyMember(object_id=2, name="Member1"),
    ]
    assert party.size == 2
    assert party.leader is not None
    assert party.leader.name == "Leader"
    assert party.get_member("Member1") is not None
    assert party.get_member("Unknown") is None


def test_object_list_find_by_name():
    from l2bot.models.world import ObjectList
    lst: ObjectList[L2Char] = ObjectList()
    c1 = L2Char(object_id=1, name="Alice")
    c2 = L2Char(object_id=2, name="Bob")
    lst.add(1, c1)
    lst.add(2, c2)
    assert lst.find_by_name("Alice") is c1
    assert lst.find_by_name("Charlie") is None
