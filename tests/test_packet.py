"""Tests for packet read/write utilities."""

from l2bot.protocol.packet import PacketReader, PacketWriter


def test_write_and_read_byte():
    pw = PacketWriter()
    pw.write_byte(0x42)
    reader = PacketReader(pw.data)
    assert reader.read_byte() == 0x42


def test_write_and_read_word():
    pw = PacketWriter()
    pw.write_word(0x1234)
    reader = PacketReader(pw.data)
    assert reader.read_word() == 0x1234


def test_write_and_read_dword():
    pw = PacketWriter()
    pw.write_dword(0xDEADBEEF)
    reader = PacketReader(pw.data)
    assert reader.read_dword() == 0xDEADBEEF


def test_write_and_read_signed_dword():
    pw = PacketWriter()
    pw.write_signed_dword(-12345)
    reader = PacketReader(pw.data)
    assert reader.read_signed_dword() == -12345


def test_write_and_read_qword():
    pw = PacketWriter()
    pw.write_qword(0x123456789ABCDEF0)
    reader = PacketReader(pw.data)
    assert reader.read_qword() == 0x123456789ABCDEF0


def test_write_and_read_string():
    pw = PacketWriter()
    pw.write_string("Hello")
    reader = PacketReader(pw.data)
    assert reader.read_string() == "Hello"


def test_write_and_read_unicode_string():
    pw = PacketWriter()
    pw.write_string("Тест")
    reader = PacketReader(pw.data)
    assert reader.read_string() == "Тест"


def test_packet_header():
    pw = PacketWriter()
    pw.write_byte(0x01)
    pw.write_dword(42)
    packet = pw.to_packet()
    # Header should be 2 bytes, total = 2 + 1 + 4 = 7
    assert len(packet) == 7
    # Size field should be 7 (little-endian)
    assert packet[0] == 7
    assert packet[1] == 0


def test_multiple_fields():
    pw = PacketWriter()
    pw.write_byte(0x04)
    pw.write_signed_dword(100)
    pw.write_signed_dword(200)
    pw.write_signed_dword(300)
    pw.write_string("TestChar")
    pw.write_dword(1)
    pw.write_qword(123456789)

    reader = PacketReader(pw.data)
    assert reader.read_byte() == 0x04
    assert reader.read_signed_dword() == 100
    assert reader.read_signed_dword() == 200
    assert reader.read_signed_dword() == 300
    assert reader.read_string() == "TestChar"
    assert reader.read_dword() == 1
    assert reader.read_qword() == 123456789


def test_remaining():
    pw = PacketWriter()
    pw.write_byte(1)
    pw.write_dword(2)
    reader = PacketReader(pw.data)
    assert reader.remaining == 5
    reader.read_byte()
    assert reader.remaining == 4
    reader.read_dword()
    assert reader.remaining == 0


def test_skip():
    pw = PacketWriter()
    pw.write_byte(1)
    pw.write_dword(0)
    pw.write_dword(42)
    reader = PacketReader(pw.data)
    reader.skip(5)  # skip byte + dword
    assert reader.read_dword() == 42


def test_read_bytes():
    pw = PacketWriter()
    pw.write_bytes(b"\x01\x02\x03\x04")
    reader = PacketReader(pw.data)
    assert reader.read_bytes(4) == b"\x01\x02\x03\x04"
