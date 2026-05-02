"""L2 Game Server client implementation.

Handles game server communication:
1. Connect to game server
2. Send protocol version
3. Receive encryption key
4. Send auth (login session keys)
5. Character selection
6. Enter world
7. Handle game packets
"""

from __future__ import annotations

import asyncio
import logging
import struct
from collections.abc import Callable
from dataclasses import dataclass
from enum import IntEnum

from l2bot.protocol.crypt import GameCrypt
from l2bot.protocol.packet import PacketReader, PacketWriter

logger = logging.getLogger(__name__)


class GameServerOpcode(IntEnum):
    # Server -> Client
    CRYPT_INIT = 0x2E
    CHAR_SELECT_INFO = 0x09
    CHAR_SELECTED = 0x0B
    CHAR_CREATE_OK = 0x0C
    CHAR_CREATE_FAIL = 0x10
    USER_INFO = 0x04
    NPC_INFO = 0x0C
    NPC_INFO_2 = 0x16
    CHAR_INFO = 0x03
    STATUS_UPDATE = 0x0E
    MOVE_TO_LOCATION = 0x01
    STOP_MOVE = 0x47
    ATTACK = 0x05
    DIE = 0x06
    REVIVE = 0x07
    MAGIC_SKILL_USE = 0x48
    MAGIC_SKILL_LAUNCHED = 0x8C
    TARGET_SELECTED = 0x29
    TARGET_UNSELECTED = 0x2A
    DROP_ITEM = 0x0C
    GET_ITEM = 0x0D
    DELETE_OBJECT = 0x08
    SYSTEM_MESSAGE = 0x62
    SAY2 = 0x4A
    SKILL_LIST = 0x5F
    ITEM_LIST = 0x1B
    SPAWN_ITEM = 0x0B
    NPC_HTML_MESSAGE = 0x0F
    PARTY_MEMBER_POSITION = 0xA7
    SOCIAL_ACTION = 0x2D
    SKILL_COOL_TIME = 0xC1
    ABNORMAL_STATUS_UPDATE = 0x85
    ACTION_FAILED = 0x25
    TELEPORT_TO_LOCATION = 0x22
    EX_PACKET = 0xFE  # Extended opcodes


class GameClientOpcode(IntEnum):
    # Client -> Server
    PROTOCOL_VERSION = 0x0E
    AUTH_LOGIN = 0x08
    CHAR_SELECT = 0x0D
    ENTER_WORLD = 0x03
    ACTION = 0x04
    MOVE_TO = 0x01
    ATTACK_REQUEST = 0x0A
    USE_SKILL = 0x2C
    USE_ITEM = 0x14
    SAY2 = 0x38
    REQUEST_TARGET_CANCEL = 0x37
    REQUEST_PICKUP = 0x0D
    LOGOUT = 0x09
    VALIDATE_POSITION = 0x48
    REQUEST_ACTION_USE = 0x45
    BYPASS_TO_SERVER = 0x21
    REQUEST_RESTART = 0x46


@dataclass
class CharacterInfo:
    name: str = ""
    char_id: int = 0
    login_name: str = ""
    session_id: int = 0
    clan_id: int = 0
    sex: int = 0
    race: int = 0
    class_id: int = 0
    active: bool = False
    x: int = 0
    y: int = 0
    z: int = 0
    hp: float = 0.0
    mp: float = 0.0
    sp: int = 0
    exp: int = 0
    level: int = 0


PacketHandler = Callable[[PacketReader], None]


class GameClient:
    """Connects to L2 game server and handles game communication."""

    PROTOCOL_VERSION = 746  # High Five

    def __init__(self, host: str, port: int = 7777) -> None:
        self._host = host
        self._port = port
        self._reader: asyncio.StreamReader | None = None
        self._writer: asyncio.StreamWriter | None = None
        self._crypt = GameCrypt()
        self._running = False
        self._handlers: dict[int, list[PacketHandler]] = {}
        self._characters: list[CharacterInfo] = []
        self._selected_char: CharacterInfo | None = None
        self._login_ok1 = 0
        self._login_ok2 = 0
        self._play_ok1 = 0
        self._play_ok2 = 0

    def set_session_keys(
        self,
        login_ok1: int,
        login_ok2: int,
        play_ok1: int,
        play_ok2: int,
    ) -> None:
        self._login_ok1 = login_ok1
        self._login_ok2 = login_ok2
        self._play_ok1 = play_ok1
        self._play_ok2 = play_ok2

    def register_handler(self, opcode: int, handler: PacketHandler) -> None:
        if opcode not in self._handlers:
            self._handlers[opcode] = []
        self._handlers[opcode].append(handler)

    def unregister_handler(self, opcode: int, handler: PacketHandler) -> None:
        if opcode in self._handlers:
            self._handlers[opcode].remove(handler)

    async def connect(self) -> None:
        self._reader, self._writer = await asyncio.open_connection(self._host, self._port)
        logger.info("Connected to game server %s:%d", self._host, self._port)

    async def close(self) -> None:
        self._running = False
        if self._writer:
            self._writer.close()
            await self._writer.wait_closed()
            self._writer = None
            self._reader = None

    async def start(self) -> None:
        """Full game server connection flow."""
        await self.connect()
        # Send protocol version (unencrypted)
        await self._send_protocol_version()
        # Receive CryptInit (unencrypted)
        await self._handle_crypt_init()
        # Send AuthLogin
        await self._send_auth_login()
        # Receive CharSelectInfo
        await self._handle_char_select_info_packet()

    async def select_character(self, index: int = 0) -> CharacterInfo | None:
        """Select a character by index."""
        if index >= len(self._characters):
            logger.error("Character index %d out of range", index)
            return None
        await self._send_char_select(index)
        reader = await self._read_packet()
        opcode = reader.read_byte()
        if opcode == GameServerOpcode.CHAR_SELECTED:
            char = self._parse_char_selected(reader)
            self._selected_char = char
            return char
        logger.warning("Expected CharSelected, got 0x%02X", opcode)
        return None

    async def enter_world(self) -> None:
        """Enter the game world."""
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.ENTER_WORLD)
        await self._send_packet(pw)
        logger.info("Entered world")

    async def start_packet_loop(self) -> None:
        """Start reading and dispatching game packets."""
        self._running = True
        while self._running:
            try:
                reader = await self._read_packet()
                opcode = reader.read_byte()
                self._dispatch(opcode, reader)
            except asyncio.IncompleteReadError:
                logger.info("Connection closed")
                break
            except Exception:
                logger.exception("Error in packet loop")
                break
        self._running = False

    def _dispatch(self, opcode: int, reader: PacketReader) -> None:
        handlers = self._handlers.get(opcode, [])
        for handler in handlers:
            try:
                handler(reader)
            except Exception:
                logger.exception("Handler error for opcode 0x%02X", opcode)

    # -- Packet I/O --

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
        raw = self._crypt.decrypt(raw)
        return PacketReader(raw)

    async def _send_packet(self, writer: PacketWriter) -> None:
        assert self._writer is not None
        data = bytearray(writer.data)
        data = self._crypt.encrypt(data)
        packet = struct.pack("<H", len(data) + 2) + data
        self._writer.write(packet)
        await self._writer.drain()

    # -- Protocol handshake --

    async def _send_protocol_version(self) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.PROTOCOL_VERSION)
        pw.write_dword(self.PROTOCOL_VERSION)
        # Write raw (no encryption yet)
        assert self._writer is not None
        packet = pw.to_packet()
        self._writer.write(packet)
        await self._writer.drain()

    async def _handle_crypt_init(self) -> None:
        raw = await self._read_raw_packet()
        reader = PacketReader(raw)
        opcode = reader.read_byte()
        if opcode != GameServerOpcode.CRYPT_INIT:
            raise ConnectionError(f"Expected CryptInit, got 0x{opcode:02X}")

        crypt_ok = reader.read_byte()
        if crypt_ok != 1:
            raise ConnectionError("Protocol version rejected by server")

        key = reader.read_bytes(8)
        self._crypt.set_key(key)
        logger.info("Game encryption initialized")

    async def _send_auth_login(self) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.AUTH_LOGIN)
        pw.write_string("")  # account name (filled by server)
        pw.write_dword(self._play_ok2)
        pw.write_dword(self._play_ok1)
        pw.write_dword(self._login_ok1)
        pw.write_dword(self._login_ok2)
        await self._send_packet(pw)

    async def _handle_char_select_info_packet(self) -> None:
        reader = await self._read_packet()
        opcode = reader.read_byte()
        if opcode != GameServerOpcode.CHAR_SELECT_INFO:
            logger.warning("Expected CharSelectInfo (0x09), got 0x%02X", opcode)
            return
        char_count = reader.read_dword()
        self._characters = []
        for _ in range(char_count):
            char = self._parse_char_info(reader)
            self._characters.append(char)
        logger.info("Found %d characters", len(self._characters))

    @staticmethod
    def _parse_char_info(reader: PacketReader) -> CharacterInfo:
        char = CharacterInfo()
        char.name = reader.read_string()
        char.char_id = reader.read_dword()
        char.login_name = reader.read_string()
        char.session_id = reader.read_dword()
        char.clan_id = reader.read_dword()
        reader.skip(4)  # builder level
        char.sex = reader.read_dword()
        char.race = reader.read_dword()
        char.class_id = reader.read_dword()
        reader.skip(4)  # active
        char.x = reader.read_signed_dword()
        char.y = reader.read_signed_dword()
        char.z = reader.read_signed_dword()
        char.hp = reader.read_double()
        char.mp = reader.read_double()
        char.sp = reader.read_dword()
        char.exp = reader.read_qword()
        char.level = reader.read_dword()
        return char

    @staticmethod
    def _parse_char_selected(reader: PacketReader) -> CharacterInfo:
        char = CharacterInfo()
        char.name = reader.read_string()
        char.char_id = reader.read_dword()
        reader.skip(4)  # title
        char.session_id = reader.read_dword()
        char.clan_id = reader.read_dword()
        reader.skip(4)  # unknown
        char.sex = reader.read_dword()
        char.race = reader.read_dword()
        char.class_id = reader.read_dword()
        reader.skip(4)  # active
        char.x = reader.read_signed_dword()
        char.y = reader.read_signed_dword()
        char.z = reader.read_signed_dword()
        return char

    async def _send_char_select(self, index: int) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.CHAR_SELECT)
        pw.write_dword(index)
        await self._send_packet(pw)

    # -- Game actions (public API) --

    async def send_move_to(self, x: int, y: int, z: int) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.MOVE_TO)
        pw.write_signed_dword(x)
        pw.write_signed_dword(y)
        pw.write_signed_dword(z)
        # origin position (current position, we use target as origin for simplicity)
        pw.write_signed_dword(x)
        pw.write_signed_dword(y)
        pw.write_signed_dword(z)
        pw.write_dword(1)  # movement type: 1 = keyboard/mouse
        await self._send_packet(pw)

    async def send_attack(self, target_oid: int, shift: bool = False) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.ATTACK_REQUEST)
        pw.write_dword(target_oid)
        # Origin (dummy)
        pw.write_signed_dword(0)
        pw.write_signed_dword(0)
        pw.write_signed_dword(0)
        pw.write_byte(1 if shift else 0)
        await self._send_packet(pw)

    async def send_use_skill(
        self,
        skill_id: int,
        ctrl: bool = False,
        shift: bool = False,
    ) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.USE_SKILL)
        pw.write_dword(skill_id)
        pw.write_dword(1 if ctrl else 0)
        pw.write_byte(1 if shift else 0)
        await self._send_packet(pw)

    async def send_use_item(self, item_oid: int, force: bool = False) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.USE_ITEM)
        pw.write_dword(item_oid)
        pw.write_dword(1 if force else 0)
        await self._send_packet(pw)

    async def send_say(self, text: str, chat_type: int = 0) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.SAY2)
        pw.write_dword(chat_type)
        pw.write_string(text)
        await self._send_packet(pw)

    async def send_target(self, oid: int) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.ACTION)
        pw.write_dword(oid)
        # Origin position
        pw.write_signed_dword(0)
        pw.write_signed_dword(0)
        pw.write_signed_dword(0)
        pw.write_byte(0)  # action type
        await self._send_packet(pw)

    async def send_cancel_target(self) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.REQUEST_TARGET_CANCEL)
        await self._send_packet(pw)

    async def send_pickup(self, oid: int, x: int, y: int, z: int) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.REQUEST_PICKUP)
        pw.write_dword(oid)
        pw.write_signed_dword(x)
        pw.write_signed_dword(y)
        pw.write_signed_dword(z)
        await self._send_packet(pw)

    async def send_bypass(self, command: str) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.BYPASS_TO_SERVER)
        pw.write_string(command)
        await self._send_packet(pw)

    async def send_logout(self) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.LOGOUT)
        await self._send_packet(pw)

    async def send_restart(self) -> None:
        pw = PacketWriter()
        pw.write_byte(GameClientOpcode.REQUEST_RESTART)
        await self._send_packet(pw)

    @property
    def characters(self) -> list[CharacterInfo]:
        return self._characters

    @property
    def selected_character(self) -> CharacterInfo | None:
        return self._selected_char

    @property
    def is_running(self) -> bool:
        return self._running
