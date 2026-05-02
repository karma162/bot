"""L2 Login Server client implementation.

Handles the full authentication chain:
1. Connect to login server
2. Receive Init packet (get Blowfish key + RSA public key)
3. Send AuthLogin (RSA-encrypted credentials)
4. Receive LoginOk
5. Request server list
6. Select server, receive PlayOk
"""

from __future__ import annotations

import asyncio
import logging
import struct
from dataclasses import dataclass, field
from enum import IntEnum

from Crypto.Cipher import PKCS1_v1_5
from Crypto.PublicKey import RSA

from l2bot.protocol.crypt import LoginCrypt
from l2bot.protocol.packet import PacketReader, PacketWriter

logger = logging.getLogger(__name__)


class LoginServerOpcode(IntEnum):
    INIT = 0x00
    LOGIN_FAIL = 0x01
    ACCOUNT_KICKED = 0x02
    LOGIN_OK = 0x03
    SERVER_LIST = 0x04
    PLAY_FAIL = 0x06
    PLAY_OK = 0x07
    GG_AUTH = 0x0B


class LoginClientOpcode(IntEnum):
    AUTH_LOGIN = 0x00
    REQUEST_SERVER_LOGIN = 0x02
    REQUEST_SERVER_LIST = 0x05
    REQUEST_GG_AUTH = 0x07


@dataclass
class ServerInfo:
    server_id: int = 0
    host: str = ""
    port: int = 0
    age_limit: int = 0
    pvp: bool = False
    online_count: int = 0
    max_players: int = 0
    status: int = 0
    server_type: int = 0
    brackets: bool = False


@dataclass
class LoginResult:
    success: bool = False
    session_key1: int = 0
    session_key2: int = 0
    login_ok1: int = 0
    login_ok2: int = 0
    servers: list[ServerInfo] = field(default_factory=list)
    play_ok1: int = 0
    play_ok2: int = 0
    error: str = ""


class LoginClient:
    """Connects to L2 login server and authenticates."""

    def __init__(self, host: str, port: int = 2106) -> None:
        self._host = host
        self._port = port
        self._reader: asyncio.StreamReader | None = None
        self._writer: asyncio.StreamWriter | None = None
        self._crypt = LoginCrypt()
        self._rsa_key: RSA.RsaKey | None = None
        self._session_id = 0
        self._result = LoginResult()

    async def connect(self) -> None:
        self._reader, self._writer = await asyncio.open_connection(self._host, self._port)
        logger.info("Connected to login server %s:%d", self._host, self._port)

    async def close(self) -> None:
        if self._writer:
            self._writer.close()
            await self._writer.wait_closed()
            self._writer = None
            self._reader = None

    async def authenticate(self, username: str, password: str) -> LoginResult:
        """Full login flow: connect, init, auth, get servers."""
        await self.connect()
        try:
            await self._handle_init()
            await self._send_gg_auth()
            await self._read_packet()  # GGAuth response
            await self._send_auth_login(username, password)
            await self._handle_login_response()
            await self._request_server_list()
            await self._handle_server_list()
        except Exception as e:
            self._result.error = str(e)
            logger.error("Login failed: %s", e)
        return self._result

    async def select_server(self, server_id: int) -> LoginResult:
        """Select a game server after successful auth."""
        await self._send_server_login(server_id)
        await self._handle_play_response()
        return self._result

    async def _read_raw_packet(self) -> bytearray:
        assert self._reader is not None
        header = await self._reader.readexactly(2)
        size = struct.unpack_from("<H", header)[0] - 2
        if size <= 0:
            return bytearray()
        data = await self._reader.readexactly(size)
        return bytearray(data)

    async def _read_packet(self) -> PacketReader:
        raw = await self._read_raw_packet()
        if self._crypt.initialized:
            raw = self._crypt.decrypt_server_packet(raw)
        return PacketReader(raw)

    async def _send_packet(self, writer: PacketWriter) -> None:
        assert self._writer is not None
        data = writer.data
        if self._crypt.initialized:
            encrypted = self._crypt.encrypt_client_packet(bytearray(data))
            packet = struct.pack("<H", len(encrypted) + 2) + encrypted
        else:
            packet = writer.to_packet()
        self._writer.write(packet)
        await self._writer.drain()

    async def _handle_init(self) -> None:
        raw = await self._read_raw_packet()
        decrypted = self._crypt.decrypt_server_packet(raw)
        decrypted = LoginCrypt.decode_xor(decrypted)

        reader = PacketReader(decrypted)
        opcode = reader.read_byte()
        if opcode != LoginServerOpcode.INIT:
            raise ConnectionError(f"Expected Init packet, got opcode 0x{opcode:02X}")

        self._session_id = reader.read_dword()
        protocol_version = reader.read_dword()
        logger.info("Login protocol version: %d, session: %d", protocol_version, self._session_id)

        rsa_key_bytes = reader.read_bytes(128)
        # L2 RSA key is scrambled - unscramble it
        rsa_key_bytes = self._unscramble_rsa_key(bytearray(rsa_key_bytes))
        self._rsa_key = self._build_rsa_key(rsa_key_bytes)

        # Read the Blowfish key for future communication
        blowfish_key = reader.read_bytes(16)
        self._crypt.set_key(bytes(blowfish_key))
        logger.info("Init packet processed, encryption enabled")

    async def _send_gg_auth(self) -> None:
        pw = PacketWriter()
        pw.write_byte(LoginClientOpcode.REQUEST_GG_AUTH)
        pw.write_dword(self._session_id)
        pw.write_dword(0x00)
        pw.write_dword(0x00)
        pw.write_dword(0x00)
        pw.write_dword(0x00)
        await self._send_packet(pw)

    async def _send_auth_login(self, username: str, password: str) -> None:
        assert self._rsa_key is not None
        # Build auth block: username (14 bytes) + password (16 bytes) = 30 bytes -> padded to 128
        user_bytes = username.lower().encode("ascii")[:14].ljust(14, b"\x00")
        pass_bytes = password.encode("ascii")[:16].ljust(16, b"\x00")

        raw_block = bytearray(128)
        raw_block[0x5E] = 0x00  # padding
        raw_block[0x00:0x0E] = user_bytes
        raw_block[0x0E:0x1E] = pass_bytes

        # RSA encrypt
        PKCS1_v1_5.new(self._rsa_key)
        # For L2, we do raw RSA (no PKCS1 padding) - use pow directly
        encrypted = self._rsa_encrypt_block(raw_block)

        pw = PacketWriter()
        pw.write_byte(LoginClientOpcode.AUTH_LOGIN)
        pw.write_bytes(encrypted)
        pw.write_dword(self._session_id)
        # GameGuard values
        pw.write_dword(0x0B)
        pw.write_dword(0x00)
        pw.write_dword(0x00)
        pw.write_dword(0x00)
        await self._send_packet(pw)

    async def _handle_login_response(self) -> None:
        reader = await self._read_packet()
        opcode = reader.read_byte()
        if opcode == LoginServerOpcode.LOGIN_OK:
            self._result.login_ok1 = reader.read_dword()
            self._result.login_ok2 = reader.read_dword()
            self._result.success = True
            logger.info("Login successful")
        elif opcode == LoginServerOpcode.LOGIN_FAIL:
            reason = reader.read_dword()
            self._result.error = f"Login failed: reason={reason}"
            self._result.success = False
            logger.error(self._result.error)
        else:
            self._result.error = f"Unexpected opcode: 0x{opcode:02X}"

    async def _request_server_list(self) -> None:
        pw = PacketWriter()
        pw.write_byte(LoginClientOpcode.REQUEST_SERVER_LIST)
        pw.write_dword(self._result.login_ok1)
        pw.write_dword(self._result.login_ok2)
        await self._send_packet(pw)

    async def _handle_server_list(self) -> None:
        reader = await self._read_packet()
        opcode = reader.read_byte()
        if opcode != LoginServerOpcode.SERVER_LIST:
            logger.warning("Expected ServerList, got 0x%02X", opcode)
            return

        server_count = reader.read_byte()
        reader.read_byte()  # last server

        for _ in range(server_count):
            srv = ServerInfo()
            srv.server_id = reader.read_byte()
            # IP address
            ip_bytes = reader.read_bytes(4)
            srv.host = ".".join(str(b) for b in ip_bytes)
            srv.port = reader.read_signed_dword()
            srv.age_limit = reader.read_byte()
            srv.pvp = reader.read_byte() == 1
            srv.online_count = reader.read_word()
            srv.max_players = reader.read_word()
            srv.status = reader.read_byte()
            srv.server_type = reader.read_signed_dword()
            srv.brackets = reader.read_byte() == 1
            self._result.servers.append(srv)

        logger.info("Received %d servers", len(self._result.servers))

    async def _send_server_login(self, server_id: int) -> None:
        pw = PacketWriter()
        pw.write_byte(LoginClientOpcode.REQUEST_SERVER_LOGIN)
        pw.write_dword(self._result.login_ok1)
        pw.write_dword(self._result.login_ok2)
        pw.write_byte(server_id)
        await self._send_packet(pw)

    async def _handle_play_response(self) -> None:
        reader = await self._read_packet()
        opcode = reader.read_byte()
        if opcode == LoginServerOpcode.PLAY_OK:
            self._result.play_ok1 = reader.read_dword()
            self._result.play_ok2 = reader.read_dword()
            logger.info("Server selection OK")
        elif opcode == LoginServerOpcode.PLAY_FAIL:
            reason = reader.read_dword()
            self._result.error = f"Play failed: reason={reason}"

    @staticmethod
    def _unscramble_rsa_key(scrambled: bytearray) -> bytes:
        """Unscramble the RSA modulus received from the login server."""
        key = bytearray(128)
        for i in range(64):
            key[i] = scrambled[0x40 + i]
        for i in range(64):
            key[0x40 + i] = scrambled[i]
        # XOR pass
        for i in range(4, 0x40, 4):
            key[i:i+4] = bytes(a ^ b for a, b in zip(key[i:i+4], key[i-4:i]))
        # Additional XOR
        xor_val = bytearray([0x00, 0x00, 0x00, 0x00])
        for i in range(0x40, 0x44):
            xor_val[i - 0x40] = key[0x40 + i - 0x40]
        for i in range(0x44, 0x80, 4):
            key[i:i+4] = bytes(a ^ b for a, b in zip(key[i:i+4], key[i-4:i]))
        return bytes(key)

    def _build_rsa_key(self, modulus: bytes) -> RSA.RsaKey:
        """Build RSA public key from modulus bytes."""
        # Convert modulus from little-endian to big-endian integer
        n = int.from_bytes(modulus, byteorder="little")
        e = 65537
        return RSA.construct((n, e))

    def _rsa_encrypt_block(self, data: bytearray) -> bytes:
        """Raw RSA encryption (no padding) for L2 auth."""
        assert self._rsa_key is not None
        n = self._rsa_key.n
        e = self._rsa_key.e
        # Convert data to integer (little-endian)
        m = int.from_bytes(data, byteorder="little")
        # RSA: c = m^e mod n
        c = pow(m, e, n)
        # Convert back to bytes (little-endian, 128 bytes)
        return c.to_bytes(128, byteorder="little")
