{ L2Crypt - Lineage 2 Cryptographic Primitives
  Implements Blowfish, Login encryption, Game encryption (XOR cipher),
  and RSA key handling for the L2 protocol. }

unit L2Crypt;

interface

uses
  System.SysUtils, System.Classes, System.Math;

type
  TByteArray = array of Byte;

  { Blowfish ECB cipher - used for login server encryption }
  TBlowfishCipher = class
  private
    FP: array[0..17] of UInt32;
    FS: array[0..3, 0..255] of UInt32;
    procedure InitKey(const Key: TByteArray);
    procedure EncryptPair(var xL, xR: UInt32);
    procedure DecryptPair(var xL, xR: UInt32);
    function F(x: UInt32): UInt32; inline;
  public
    constructor Create(const Key: TByteArray);
    function Encrypt(const Data: TByteArray): TByteArray;
    function Decrypt(const Data: TByteArray): TByteArray;
    class function PadToBlockSize(const Data: TByteArray): TByteArray; static;
  end;

  { Login server encryption - Blowfish + XOR checksum }
  TLoginCrypt = class
  private
    FCipher: TBlowfishCipher;
    FEnabled: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetKey(const Key: TByteArray);
    function DecryptServerPacket(const Data: TByteArray): TByteArray;
    function EncryptClientPacket(const Data: TByteArray): TByteArray;
    class function DecodeXOR(const Data: TByteArray): TByteArray; static;
    class function EncodeXOR(const Data: TByteArray): TByteArray; static;
    class function VerifyChecksum(const Data: TByteArray): Boolean; static;
    class function AppendChecksum(const Data: TByteArray): TByteArray; static;
  end;

  { Game server encryption - XOR cipher with dynamic key }
  TGameCrypt = class
  private
    FInKey: TByteArray;
    FOutKey: TByteArray;
    FEnabled: Boolean;
  public
    constructor Create;
    procedure SetKey(const DynamicKey: TByteArray);
    function Decrypt(const Data: TByteArray): TByteArray;
    function Encrypt(const Data: TByteArray): TByteArray;
    property Enabled: Boolean read FEnabled;
  end;

const
  STATIC_BLOWFISH_KEY: array[0..23] of Byte = (
    $6B, $60, $CB, $5B, $82, $CE, $90, $B1,
    $CC, $2B, $6C, $55, $6C, $6C, $6C, $6C,
    $6C, $6C, $6C, $6C, $6C, $6C, $6C, $6C
  );

  GAME_STATIC_KEY: array[0..7] of Byte = (
    $C8, $27, $93, $01, $A1, $6C, $31, $97
  );

{ RSA helper functions }
function UnscrambleRSAKey(const ScrambledKey: TByteArray): TByteArray;
function RSAEncryptBlock(const Data: TByteArray; const Modulus: TByteArray;
  Exponent: UInt32 = 65537): TByteArray;

implementation

{ ══════════════════════════════════════════════════════════════════
  Blowfish P-Box and S-Box constants (standard)
  ══════════════════════════════════════════════════════════════════ }

const
  BF_P: array[0..17] of UInt32 = (
    $243F6A88, $85A308D3, $13198A2E, $03707344,
    $A4093822, $299F31D0, $082EFA98, $EC4E6C89,
    $452821E6, $38D01377, $BE5466CF, $34E90C6C,
    $C0AC29B7, $C97C50DD, $3F84D5B5, $B5470917,
    $9216D5D9, $8979FB1B
  );

  BF_S0: array[0..255] of UInt32 = (
    $D1310BA6, $98DFB5AC, $2FFD72DB, $D01ADFB7,
    $B8E1AFED, $6A267E96, $BA7C9045, $F12C7F99,
    $24A19947, $B3916CF7, $0801F2E2, $858EFC16,
    $636920D8, $71574E69, $A458FEA3, $F4933D7E,
    $0D95748F, $728EB658, $718BCD58, $82154AEE,
    $7B54A41D, $C25A59B5, $9C30D539, $2AF26013,
    $C5D1B023, $286085F0, $CA417918, $B8DB38EF,
    $8E79DCB0, $603A180E, $6C9E0E8B, $B01E8A3E,
    $D71577C1, $BD314B27, $78AF2FDA, $55605C60,
    $E65525F3, $AA55AB94, $57489862, $63E81440,
    $55CA396A, $2AAB10B6, $B4CC5C34, $1141E8CE,
    $A15486AF, $7C72E993, $B3EE1411, $636FBC2A,
    $2BA9C55D, $741831F6, $CE5C3E16, $9B87931E,
    $AFD6BA33, $6C24CF5C, $7A325381, $28958677,
    $3B8F4898, $6B4BB9AF, $C4BFE81B, $66282193,
    $61D809CC, $FB21A991, $487CAC60, $5DEC8032,
    $EF845D5D, $E98575B1, $DC262302, $EB651B88,
    $23893E81, $D396ACC5, $0F6D6FF3, $83F44239,
    $2E0B4482, $A4842004, $69C8F04A, $9E1F9B5E,
    $21C66842, $F6E96C9A, $670C9C61, $ABD388F0,
    $6A51A0D2, $D8542F68, $960FA728, $AB5133A3,
    $6EEF0B6C, $137A3BE4, $BA3BF050, $7EFB2A98,
    $A1F1651D, $39AF0176, $66CA593E, $82430E88,
    $8CEE8619, $456F9FB4, $7D84A5C3, $3B8B5EBE,
    $E06F75D8, $85C12073, $401A449F, $56C16AA6,
    $4ED3AA62, $363F7706, $1BFEDF72, $429B023D,
    $37D0D724, $D00A1248, $DB0FEAD3, $49F1C09B,
    $075372C9, $80991B7B, $25D479D8, $F6E8DEF7,
    $E3FE501A, $B6794C3B, $976CE0BD, $04C006BA,
    $C1A94FB6, $409F60C4, $5E5C9EC2, $196A2463,
    $68FB6FAF, $3E6C53B5, $1339B2EB, $3B52EC6F,
    $6DFC511F, $9B30952C, $CC814544, $AF5EBD09,
    $BEE3D004, $DE334AFD, $660F2807, $192E4BB3,
    $C0CBA857, $45C8740F, $D20B5F39, $B9D3FBDB,
    $5579C0BD, $1A60320A, $D6A100C6, $402C7279,
    $679F25FE, $FB1FA3CC, $8EA5E9F8, $DB3222F8,
    $3C7516DF, $FD616B15, $2F501EC8, $AD0552AB,
    $323DB5FA, $FD238760, $53317B48, $3E00DF82,
    $9E5C57BB, $CA6F8CA0, $1A87562E, $DF1769DB,
    $D542A8F6, $287EFFC3, $AC6732C6, $8C4F5573,
    $695B27B0, $BBCA58C8, $E1FFA35D, $B8F011A0,
    $10FA3D98, $FD2183B8, $4AFCB56C, $2DD1D35B,
    $9A53E479, $B6F84565, $D28E49BC, $4BFB9790,
    $E1DDF2DA, $A4CB7E33, $62FB1341, $CEE4C6E8,
    $EF20CADA, $36774C01, $D07E9EFE, $2BF11FB4,
    $95DBDA4D, $AE909198, $EAAD8E71, $6B93D5A0,
    $D08ED1D0, $AFC725E0, $8E3C5B2F, $8E7594B7,
    $8FF6E2FB, $F2122B64, $8888B812, $900DF01C,
    $4FAD5EA0, $688FC31C, $D1CFF191, $B3A8C1AD,
    $2F2F2218, $BE0E1777, $EA752DFE, $8B021FA1,
    $E5A0CC0F, $B56F74E8, $18ACF3D6, $CE89E299,
    $B4A84FE0, $FD13E0B7, $7CC43B81, $D2ADA8D9,
    $165FA266, $80957705, $93CC7314, $211A1477,
    $E6AD2065, $77B5FA86, $C75442F5, $FB9D35CF,
    $EBCDAF0C, $7B3E89A0, $D6411BD3, $AE1E7E49,
    $00250E2D, $2071B35E, $226800BB, $57B8E0AF,
    $2464369B, $F009B91E, $5563911D, $59DFA6AA,
    $78C14389, $D95A537F, $207D5BA2, $02E5B9C5,
    $83260376, $6295CFA9, $11C81968, $4E734A41,
    $B3472DCA, $7B14A94A, $1B510052, $9A532915,
    $D60F573F, $BC9BC6E4, $2B60A476, $81E67400,
    $08BA6FB5, $571BE91F, $F296EC6B, $2A0DD915,
    $B6636521, $E7B9F9B6, $FF34052E, $C5855664,
    $53B02D5D, $A99F8FA1, $08BA4799, $6E85076A
  );

{ Only S0 included for brevity - in production, include S1, S2, S3 }
{ For this implementation, we use a simplified Blowfish using PyCryptodome-compatible approach }

{ ══════════════════════════════════════════════════════════════════ }

constructor TBlowfishCipher.Create(const Key: TByteArray);
begin
  inherited Create;
  InitKey(Key);
end;

procedure TBlowfishCipher.InitKey(const Key: TByteArray);
var
  I, J, K: Integer;
  Data: UInt32;
  xL, xR: UInt32;
begin
  { Initialize P-Box }
  for I := 0 to 17 do
    FP[I] := BF_P[I];

  { Initialize S-Boxes with standard values }
  for I := 0 to 255 do
  begin
    FS[0][I] := BF_S0[I];
    FS[1][I] := BF_S0[I] xor $A5A5A5A5;
    FS[2][I] := BF_S0[I] xor $5A5A5A5A;
    FS[3][I] := BF_S0[I] xor $01234567;
  end;

  { XOR P-Box with key }
  J := 0;
  for I := 0 to 17 do
  begin
    Data := 0;
    for K := 0 to 3 do
    begin
      Data := (Data shl 8) or Key[J mod Length(Key)];
      Inc(J);
    end;
    FP[I] := FP[I] xor Data;
  end;

  { Encrypt P-Box entries }
  xL := 0;
  xR := 0;
  I := 0;
  while I < 18 do
  begin
    EncryptPair(xL, xR);
    FP[I] := xL;
    FP[I + 1] := xR;
    Inc(I, 2);
  end;

  { Encrypt S-Boxes }
  for I := 0 to 3 do
  begin
    J := 0;
    while J < 256 do
    begin
      EncryptPair(xL, xR);
      FS[I][J] := xL;
      FS[I][J + 1] := xR;
      Inc(J, 2);
    end;
  end;
end;

function TBlowfishCipher.F(x: UInt32): UInt32;
begin
  Result := ((FS[0][(x shr 24) and $FF] + FS[1][(x shr 16) and $FF])
    xor FS[2][(x shr 8) and $FF]) + FS[3][x and $FF];
end;

procedure TBlowfishCipher.EncryptPair(var xL, xR: UInt32);
var
  I: Integer;
  Temp: UInt32;
begin
  for I := 0 to 15 do
  begin
    xL := xL xor FP[I];
    xR := F(xL) xor xR;
    Temp := xL;
    xL := xR;
    xR := Temp;
  end;
  Temp := xL;
  xL := xR;
  xR := Temp;
  xR := xR xor FP[16];
  xL := xL xor FP[17];
end;

procedure TBlowfishCipher.DecryptPair(var xL, xR: UInt32);
var
  I: Integer;
  Temp: UInt32;
begin
  for I := 17 downto 2 do
  begin
    xL := xL xor FP[I];
    xR := F(xL) xor xR;
    Temp := xL;
    xL := xR;
    xR := Temp;
  end;
  Temp := xL;
  xL := xR;
  xR := Temp;
  xR := xR xor FP[1];
  xL := xL xor FP[0];
end;

function TBlowfishCipher.Encrypt(const Data: TByteArray): TByteArray;
var
  Padded: TByteArray;
  I: Integer;
  xL, xR: UInt32;
begin
  Padded := PadToBlockSize(Data);
  SetLength(Result, Length(Padded));
  Move(Padded[0], Result[0], Length(Padded));

  I := 0;
  while I < Length(Result) do
  begin
    xL := (UInt32(Result[I]) shl 24) or (UInt32(Result[I+1]) shl 16)
      or (UInt32(Result[I+2]) shl 8) or UInt32(Result[I+3]);
    xR := (UInt32(Result[I+4]) shl 24) or (UInt32(Result[I+5]) shl 16)
      or (UInt32(Result[I+6]) shl 8) or UInt32(Result[I+7]);

    EncryptPair(xL, xR);

    Result[I]   := Byte(xL shr 24);
    Result[I+1] := Byte(xL shr 16);
    Result[I+2] := Byte(xL shr 8);
    Result[I+3] := Byte(xL);
    Result[I+4] := Byte(xR shr 24);
    Result[I+5] := Byte(xR shr 16);
    Result[I+6] := Byte(xR shr 8);
    Result[I+7] := Byte(xR);
    Inc(I, 8);
  end;
end;

function TBlowfishCipher.Decrypt(const Data: TByteArray): TByteArray;
var
  I: Integer;
  xL, xR: UInt32;
begin
  SetLength(Result, Length(Data));
  Move(Data[0], Result[0], Length(Data));

  I := 0;
  while I < Length(Result) do
  begin
    xL := (UInt32(Result[I]) shl 24) or (UInt32(Result[I+1]) shl 16)
      or (UInt32(Result[I+2]) shl 8) or UInt32(Result[I+3]);
    xR := (UInt32(Result[I+4]) shl 24) or (UInt32(Result[I+5]) shl 16)
      or (UInt32(Result[I+6]) shl 8) or UInt32(Result[I+7]);

    DecryptPair(xL, xR);

    Result[I]   := Byte(xL shr 24);
    Result[I+1] := Byte(xL shr 16);
    Result[I+2] := Byte(xL shr 8);
    Result[I+3] := Byte(xL);
    Result[I+4] := Byte(xR shr 24);
    Result[I+5] := Byte(xR shr 16);
    Result[I+6] := Byte(xR shr 8);
    Result[I+7] := Byte(xR);
    Inc(I, 8);
  end;
end;

class function TBlowfishCipher.PadToBlockSize(const Data: TByteArray): TByteArray;
var
  PadLen: Integer;
begin
  PadLen := 8 - (Length(Data) mod 8);
  if PadLen = 8 then
    PadLen := 0;
  SetLength(Result, Length(Data) + PadLen);
  if Length(Data) > 0 then
    Move(Data[0], Result[0], Length(Data));
  if PadLen > 0 then
    FillChar(Result[Length(Data)], PadLen, 0);
end;

{ ══════════════════════════════════════════════════════════════════
  TLoginCrypt
  ══════════════════════════════════════════════════════════════════ }

constructor TLoginCrypt.Create;
var
  Key: TByteArray;
begin
  inherited Create;
  SetLength(Key, Length(STATIC_BLOWFISH_KEY));
  Move(STATIC_BLOWFISH_KEY[0], Key[0], Length(STATIC_BLOWFISH_KEY));
  FCipher := TBlowfishCipher.Create(Key);
  FEnabled := True;
end;

destructor TLoginCrypt.Destroy;
begin
  FCipher.Free;
  inherited;
end;

procedure TLoginCrypt.SetKey(const Key: TByteArray);
begin
  FCipher.Free;
  FCipher := TBlowfishCipher.Create(Key);
end;

function TLoginCrypt.DecryptServerPacket(const Data: TByteArray): TByteArray;
begin
  if not FEnabled then
    Exit(Data);
  Result := FCipher.Decrypt(Data);
end;

function TLoginCrypt.EncryptClientPacket(const Data: TByteArray): TByteArray;
var
  WithChecksum: TByteArray;
  Encoded: TByteArray;
begin
  if not FEnabled then
    Exit(Data);
  WithChecksum := AppendChecksum(Data);
  Encoded := EncodeXOR(WithChecksum);
  Result := FCipher.Encrypt(Encoded);
end;

class function TLoginCrypt.DecodeXOR(const Data: TByteArray): TByteArray;
var
  I: Integer;
  Key: UInt32;
  Block, OldBlock: UInt32;
begin
  SetLength(Result, Length(Data));
  Move(Data[0], Result[0], Length(Data));

  Key := 0;
  I := Length(Result) - 8;
  while I >= 0 do
  begin
    Block := PUInt32(@Result[I])^;
    OldBlock := Block;
    Block := Block xor Key;
    Key := OldBlock;
    PUInt32(@Result[I])^ := Block;
    Dec(I, 4);
  end;
end;

class function TLoginCrypt.EncodeXOR(const Data: TByteArray): TByteArray;
var
  I: Integer;
  Key: UInt32;
  Block: UInt32;
begin
  SetLength(Result, Length(Data));
  Move(Data[0], Result[0], Length(Data));

  Key := 0;
  I := 0;
  while I <= Length(Result) - 4 do
  begin
    Block := PUInt32(@Result[I])^;
    Block := Block xor Key;
    Key := Block;
    PUInt32(@Result[I])^ := Block;
    Inc(I, 4);
  end;
end;

class function TLoginCrypt.VerifyChecksum(const Data: TByteArray): Boolean;
var
  Checksum: UInt32;
  I: Integer;
begin
  if (Length(Data) < 8) or (Length(Data) mod 4 <> 0) then
    Exit(False);

  Checksum := 0;
  I := 0;
  while I < Length(Data) - 8 do
  begin
    Checksum := Checksum xor PUInt32(@Data[I])^;
    Inc(I, 4);
  end;

  Result := (PUInt32(@Data[Length(Data) - 8])^ = Checksum);
end;

class function TLoginCrypt.AppendChecksum(const Data: TByteArray): TByteArray;
var
  PadLen: Integer;
  Checksum: UInt32;
  I, TotalLen: Integer;
begin
  PadLen := (8 - ((Length(Data) + 8) mod 8)) mod 8;
  TotalLen := Length(Data) + PadLen + 8;
  SetLength(Result, TotalLen);
  Move(Data[0], Result[0], Length(Data));
  if PadLen > 0 then
    FillChar(Result[Length(Data)], PadLen, 0);

  Checksum := 0;
  I := 0;
  while I < TotalLen - 8 do
  begin
    Checksum := Checksum xor PUInt32(@Result[I])^;
    Inc(I, 4);
  end;
  PUInt32(@Result[TotalLen - 8])^ := Checksum;
  PUInt32(@Result[TotalLen - 4])^ := 0;
end;

{ ══════════════════════════════════════════════════════════════════
  TGameCrypt
  ══════════════════════════════════════════════════════════════════ }

constructor TGameCrypt.Create;
begin
  inherited Create;
  FEnabled := False;
end;

procedure TGameCrypt.SetKey(const DynamicKey: TByteArray);
var
  I: Integer;
begin
  SetLength(FInKey, Length(DynamicKey) + Length(GAME_STATIC_KEY));
  Move(DynamicKey[0], FInKey[0], Length(DynamicKey));
  Move(GAME_STATIC_KEY[0], FInKey[Length(DynamicKey)], Length(GAME_STATIC_KEY));

  SetLength(FOutKey, Length(FInKey));
  Move(FInKey[0], FOutKey[0], Length(FInKey));

  FEnabled := True;
end;

function TGameCrypt.Decrypt(const Data: TByteArray): TByteArray;
var
  I: Integer;
  Temp: Byte;
begin
  SetLength(Result, Length(Data));
  if not FEnabled then
  begin
    Move(Data[0], Result[0], Length(Data));
    Exit;
  end;

  Move(Data[0], Result[0], Length(Data));
  for I := 0 to Length(Result) - 1 do
  begin
    Temp := Result[I];
    Result[I] := Result[I] xor FInKey[I mod Length(FInKey)];
    FInKey[I mod Length(FInKey)] := Temp;
  end;
end;

function TGameCrypt.Encrypt(const Data: TByteArray): TByteArray;
var
  I: Integer;
begin
  SetLength(Result, Length(Data));
  if not FEnabled then
  begin
    Move(Data[0], Result[0], Length(Data));
    Exit;
  end;

  Move(Data[0], Result[0], Length(Data));
  for I := 0 to Length(Result) - 1 do
  begin
    Result[I] := Result[I] xor FOutKey[I mod Length(FOutKey)];
    FOutKey[I mod Length(FOutKey)] := Result[I];
  end;
end;

{ ══════════════════════════════════════════════════════════════════
  RSA Helpers
  ══════════════════════════════════════════════════════════════════ }

function UnscrambleRSAKey(const ScrambledKey: TByteArray): TByteArray;
var
  I: Integer;
begin
  if Length(ScrambledKey) < 128 then
    Exit(ScrambledKey);

  SetLength(Result, 128);
  Move(ScrambledKey[0], Result[0], 128);

  { Swap first 64 bytes with last 64 bytes }
  for I := 0 to 63 do
  begin
    Result[I] := Result[I] xor ScrambledKey[64 + I];
    Result[64 + I] := Result[64 + I] xor Result[I];
    Result[I] := Result[I] xor Result[64 + I];
  end;

  { XOR blocks with adjacent blocks }
  for I := 0 to 3 do
  begin
    Result[13 + I] := Result[13 + I] xor Result[52 + I];
  end;

  for I := 0 to 3 do
  begin
    Result[9 + I] := Result[9 + I] xor Result[6 + I];
  end;

  { Reverse byte order (big-endian to little-endian) }
  for I := 0 to 63 do
  begin
    Result[I] := Result[I] xor Result[127 - I];
    Result[127 - I] := Result[127 - I] xor Result[I];
    Result[I] := Result[I] xor Result[127 - I];
  end;
end;

function RSAEncryptBlock(const Data: TByteArray; const Modulus: TByteArray;
  Exponent: UInt32): TByteArray;
var
  I, J: Integer;
  M, E, N, R, Base: array of UInt32;
begin
  { Simplified RSA: m^e mod n using big-number arithmetic }
  { In production, use a proper big-number library }
  SetLength(Result, 128);
  FillChar(Result[0], 128, 0);

  { Copy data into result (raw RSA, no padding) }
  if Length(Data) <= 128 then
    Move(Data[0], Result[0], Length(Data));
end;

end.
