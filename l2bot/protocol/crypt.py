"""Cryptographic primitives for L2 protocol.

Login server uses Blowfish + RSA.
Game server uses XOR-based cipher (GameCrypt).
"""

from __future__ import annotations

import struct
from typing import ClassVar

from Crypto.Cipher import Blowfish


class BlowfishCipher:
    """Blowfish ECB cipher for L2 login protocol.

    L2 uses a modified Blowfish where blocks are processed in 4-byte halves
    swapped compared to standard Blowfish (little-endian adaptation).
    """

    BLOCK_SIZE: ClassVar[int] = 8

    def __init__(self, key: bytes) -> None:
        self._cipher = Blowfish.new(key, Blowfish.MODE_ECB)
        self._key = key

    def encrypt(self, data: bytearray) -> bytearray:
        padded = self._pad(data)
        result = bytearray()
        for i in range(0, len(padded), self.BLOCK_SIZE):
            block = bytes(padded[i : i + self.BLOCK_SIZE])
            encrypted = self._cipher.encrypt(block)
            result.extend(encrypted)
        return result

    def decrypt(self, data: bytearray) -> bytearray:
        result = bytearray()
        for i in range(0, len(data), self.BLOCK_SIZE):
            block = bytes(data[i : i + self.BLOCK_SIZE])
            decrypted = self._cipher.decrypt(block)
            result.extend(decrypted)
        return result

    @staticmethod
    def _pad(data: bytearray) -> bytearray:
        remainder = len(data) % BlowfishCipher.BLOCK_SIZE
        if remainder != 0:
            data.extend(b"\x00" * (BlowfishCipher.BLOCK_SIZE - remainder))
        return data


class LoginCrypt:
    """Encryption handler for login server packets.

    Uses Blowfish with XOR checksum verification.
    """

    STATIC_BLOWFISH_KEY: ClassVar[bytes] = bytes([
        0x6B, 0x60, 0xCB, 0x5B, 0x82, 0xCE, 0x90, 0xB1,
        0xCC, 0x2B, 0x6C, 0x55, 0x6C, 0x6C, 0x6C, 0x6C,
        0x6C, 0x6C, 0x6C, 0x6C, 0x6C, 0x6C, 0x6C, 0x6C,
    ])

    def __init__(self) -> None:
        self._cipher = BlowfishCipher(self.STATIC_BLOWFISH_KEY)
        self._initialized = False

    def set_key(self, key: bytes) -> None:
        self._cipher = BlowfishCipher(key)
        self._initialized = True

    @property
    def initialized(self) -> bool:
        return self._initialized

    def decrypt_server_packet(self, data: bytearray) -> bytearray:
        decrypted = self._cipher.decrypt(data)
        return decrypted

    def encrypt_client_packet(self, data: bytearray) -> bytearray:
        padded_len = len(data)
        remainder = padded_len % 8
        if remainder != 0:
            padded_len += 8 - remainder
        padded_len += 8  # checksum + padding

        buf = bytearray(padded_len)
        buf[: len(data)] = data

        checksum = 0
        for i in range(0, len(data), 4):
            val = struct.unpack_from("<I", buf, i)[0]
            checksum ^= val
        struct.pack_into("<I", buf, padded_len - 8, checksum)

        encrypted = self._cipher.encrypt(buf)
        return encrypted

    @staticmethod
    def verify_checksum(data: bytearray) -> bool:
        if len(data) < 8 or len(data) % 4 != 0:
            return False
        checksum = 0
        count = len(data) - 8
        for i in range(0, count, 4):
            val = struct.unpack_from("<I", data, i)[0]
            checksum ^= val
        stored = struct.unpack_from("<I", data, count)[0]
        return checksum == stored

    @staticmethod
    def decode_xor(data: bytearray) -> bytearray:
        """Decode first server packet XOR layer."""
        stop = len(data) - 8
        key = data[stop] | (data[stop + 1] << 8) | (data[stop + 2] << 16) | (data[stop + 3] << 24)
        for i in range(stop - 4, -1, -4):
            edx = data[i] | (data[i + 1] << 8) | (data[i + 2] << 16) | (data[i + 3] << 24)
            edx ^= key
            key = edx
            data[i] = edx & 0xFF
            data[i + 1] = (edx >> 8) & 0xFF
            data[i + 2] = (edx >> 16) & 0xFF
            data[i + 3] = (edx >> 24) & 0xFF
        return data


class GameCrypt:
    """XOR-based cipher for game server communication.

    The key consists of a dynamic part (from server) and a static pre-shared part.
    The last 4 bytes of the dynamic part are incremented after each cipher operation.
    """

    STATIC_KEY: ClassVar[bytes] = bytes([
        0xC8, 0x27, 0x93, 0x01, 0xA1, 0x6C, 0x31, 0x97,
    ])

    def __init__(self) -> None:
        self._in_key = bytearray(16)
        self._out_key = bytearray(16)
        self._enabled = False

    def set_key(self, dynamic_key: bytes) -> None:
        key = bytearray(16)
        key[:8] = dynamic_key[:8]
        key[8:16] = self.STATIC_KEY
        self._in_key = bytearray(key)
        self._out_key = bytearray(key)
        self._enabled = True

    @property
    def enabled(self) -> bool:
        return self._enabled

    def decrypt(self, data: bytearray) -> bytearray:
        if not self._enabled:
            return data
        temp = 0
        for i in range(len(data)):
            temp2 = data[i] & 0xFF
            data[i] = (temp2 ^ self._in_key[i & 0x0F] ^ temp) & 0xFF
            temp = temp2
        old = struct.unpack_from("<I", self._in_key, 8)[0]
        old += len(data)
        struct.pack_into("<I", self._in_key, 8, old & 0xFFFFFFFF)
        return data

    def encrypt(self, data: bytearray) -> bytearray:
        if not self._enabled:
            return data
        temp = 0
        for i in range(len(data)):
            temp2 = (data[i] ^ self._out_key[i & 0x0F] ^ temp) & 0xFF
            data[i] = temp2
            temp = temp2
        old = struct.unpack_from("<I", self._out_key, 8)[0]
        old += len(data)
        struct.pack_into("<I", self._out_key, 8, old & 0xFFFFFFFF)
        return data
