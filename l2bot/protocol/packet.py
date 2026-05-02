"""L2 packet read/write utilities.

All L2 packets have a 2-byte header (size) followed by content.
Content starts with opcode(s), then data fields in little-endian.
"""

from __future__ import annotations

import struct
from typing import Self


class PacketReader:
    """Reads fields from a raw L2 packet buffer."""

    def __init__(self, data: bytes | bytearray) -> None:
        self._data = data if isinstance(data, bytearray) else bytearray(data)
        self._pos = 0

    @property
    def remaining(self) -> int:
        return len(self._data) - self._pos

    @property
    def position(self) -> int:
        return self._pos

    def read_byte(self) -> int:
        val = self._data[self._pos]
        self._pos += 1
        return val

    def read_word(self) -> int:
        val = struct.unpack_from("<H", self._data, self._pos)[0]
        self._pos += 2
        return val

    def read_dword(self) -> int:
        val = struct.unpack_from("<I", self._data, self._pos)[0]
        self._pos += 4
        return val

    def read_signed_dword(self) -> int:
        val = struct.unpack_from("<i", self._data, self._pos)[0]
        self._pos += 4
        return val

    def read_qword(self) -> int:
        val = struct.unpack_from("<Q", self._data, self._pos)[0]
        self._pos += 8
        return val

    def read_signed_qword(self) -> int:
        val = struct.unpack_from("<q", self._data, self._pos)[0]
        self._pos += 8
        return val

    def read_double(self) -> float:
        val = struct.unpack_from("<d", self._data, self._pos)[0]
        self._pos += 8
        return val

    def read_string(self) -> str:
        chars: list[str] = []
        while self._pos + 1 < len(self._data):
            char = struct.unpack_from("<H", self._data, self._pos)[0]
            self._pos += 2
            if char == 0:
                break
            chars.append(chr(char))
        return "".join(chars)

    def read_bytes(self, count: int) -> bytes:
        data = bytes(self._data[self._pos : self._pos + count])
        self._pos += count
        return data

    def skip(self, count: int) -> None:
        self._pos += count


class PacketWriter:
    """Builds an L2 packet buffer."""

    def __init__(self) -> None:
        self._data = bytearray()

    @property
    def data(self) -> bytearray:
        return self._data

    @property
    def size(self) -> int:
        return len(self._data)

    def write_byte(self, val: int) -> Self:
        self._data.append(val & 0xFF)
        return self

    def write_word(self, val: int) -> Self:
        self._data.extend(struct.pack("<H", val & 0xFFFF))
        return self

    def write_dword(self, val: int) -> Self:
        self._data.extend(struct.pack("<I", val & 0xFFFFFFFF))
        return self

    def write_signed_dword(self, val: int) -> Self:
        self._data.extend(struct.pack("<i", val))
        return self

    def write_qword(self, val: int) -> Self:
        self._data.extend(struct.pack("<Q", val & 0xFFFFFFFFFFFFFFFF))
        return self

    def write_double(self, val: float) -> Self:
        self._data.extend(struct.pack("<d", val))
        return self

    def write_string(self, val: str) -> Self:
        for ch in val:
            self._data.extend(struct.pack("<H", ord(ch)))
        self._data.extend(struct.pack("<H", 0))  # null terminator
        return self

    def write_bytes(self, val: bytes | bytearray) -> Self:
        self._data.extend(val)
        return self

    def to_packet(self) -> bytearray:
        """Build final packet with 2-byte size header."""
        size = len(self._data) + 2
        packet = bytearray(struct.pack("<H", size))
        packet.extend(self._data)
        return packet
