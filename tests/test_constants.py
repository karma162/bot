"""Tests for game constants."""

from l2bot.data.constants import get_class_name, get_item_name, get_race_name


def test_race_names():
    assert get_race_name(0) == "Human"
    assert get_race_name(1) == "Elf"
    assert get_race_name(5) == "Kamael"
    assert "Unknown" in get_race_name(99)


def test_class_names():
    assert get_class_name(0) == "Human Fighter"
    assert get_class_name(88) == "Duelist"
    assert get_class_name(97) == "Cardinal"
    assert "Unknown" in get_class_name(999)


def test_item_names():
    assert get_item_name(57) == "Adena"
    assert get_item_name(1539) == "Greater Healing Potion"
    assert "Item#" in get_item_name(99999)
