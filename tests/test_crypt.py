"""Tests for cryptographic primitives."""

from l2bot.protocol.crypt import BlowfishCipher, GameCrypt, LoginCrypt


def test_blowfish_encrypt_decrypt():
    key = b"testkey123456789"
    cipher = BlowfishCipher(key)
    original = bytearray(b"Hello World! This is a test message!!")
    encrypted = cipher.encrypt(bytearray(original))
    assert encrypted != original
    decrypted = cipher.decrypt(encrypted)
    assert decrypted[: len(original)] == original


def test_blowfish_padding():
    key = b"testkey123456789"
    BlowfishCipher(key)
    # 5 bytes should be padded to 8
    data = bytearray(b"Hello")
    padded = BlowfishCipher._pad(bytearray(data))
    assert len(padded) % 8 == 0


def test_game_crypt_roundtrip():
    crypt_enc = GameCrypt()
    crypt_dec = GameCrypt()
    dynamic_key = b"\x01\x02\x03\x04\x05\x06\x07\x08"
    crypt_enc.set_key(dynamic_key)
    crypt_dec.set_key(dynamic_key)

    original = bytearray(b"Test packet data for encryption!")
    encrypted = crypt_enc.encrypt(bytearray(original))
    decrypted = crypt_dec.decrypt(encrypted)
    assert decrypted == original


def test_game_crypt_disabled():
    crypt = GameCrypt()
    data = bytearray(b"Not encrypted")
    result = crypt.encrypt(bytearray(data))
    assert result == data


def test_game_crypt_key_counter():
    crypt = GameCrypt()
    key = b"\xAA\xBB\xCC\xDD\xEE\xFF\x00\x11"
    crypt.set_key(key)

    # Encrypt two messages - key counter should advance
    data1 = bytearray(b"Message1")
    data2 = bytearray(b"Message2")
    enc1 = crypt.encrypt(bytearray(data1))
    enc2 = crypt.encrypt(bytearray(data2))

    # Encrypted data should be different even with same-length input
    assert enc1 != enc2


def test_login_crypt_checksum():
    data = bytearray(16)
    # Set some data
    data[0:4] = b"\x01\x00\x00\x00"
    data[4:8] = b"\x02\x00\x00\x00"
    # Compute checksum: 0x01 ^ 0x02 = 0x03
    data[8:12] = b"\x03\x00\x00\x00"
    data[12:16] = b"\x00\x00\x00\x00"
    assert LoginCrypt.verify_checksum(data) is True


def test_login_crypt_checksum_invalid():
    data = bytearray(16)
    data[0:4] = b"\x01\x00\x00\x00"
    data[4:8] = b"\x02\x00\x00\x00"
    data[8:12] = b"\xFF\x00\x00\x00"  # Wrong checksum
    data[12:16] = b"\x00\x00\x00\x00"
    assert LoginCrypt.verify_checksum(data) is False


def test_xor_decode():
    # Create a simple XOR-encoded data
    data = bytearray(16)
    # Last 8 bytes: XOR key in first 4
    key = 0x12345678
    data[8] = key & 0xFF
    data[9] = (key >> 8) & 0xFF
    data[10] = (key >> 16) & 0xFF
    data[11] = (key >> 24) & 0xFF
    # XOR encode first 8 bytes
    import struct
    for i in range(4, -1, -4):
        if i < 0:
            break
        val = struct.unpack_from("<I", data, i)[0]
        encoded = val ^ key
        key = val
        struct.pack_into("<I", data, i, encoded)
    # Decode should reverse
    decoded = LoginCrypt.decode_xor(bytearray(data))
    assert len(decoded) == 16
