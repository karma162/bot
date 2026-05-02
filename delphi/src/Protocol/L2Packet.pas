{ L2Packet - Lineage 2 Packet Reader/Writer
  Handles reading and writing L2 wire-format packets with
  little-endian encoding and null-terminated wide strings. }

unit L2Packet;

interface

uses
  System.SysUtils, System.Classes;

type
  TByteArray = array of Byte;

  { Reads fields from a raw L2 packet buffer }
  TPacketReader = class
  private
    FData: TByteArray;
    FPos: Integer;
  public
    constructor Create(const Data: TByteArray);
    function ReadByte: Byte;
    function ReadWord: Word;
    function ReadDWord: Cardinal;
    function ReadSignedDWord: Integer;
    function ReadQWord: UInt64;
    function ReadDouble: Double;
    function ReadString: string;
    function ReadBytes(Count: Integer): TByteArray;
    procedure Skip(Count: Integer);
    function Remaining: Integer;
    property Position: Integer read FPos write FPos;
    property Data: TByteArray read FData;
  end;

  { Builds L2 packets with 2-byte size header }
  TPacketWriter = class
  private
    FStream: TMemoryStream;
  public
    constructor Create;
    destructor Destroy; override;
    procedure WriteByte(Value: Byte);
    procedure WriteWord(Value: Word);
    procedure WriteDWord(Value: Cardinal);
    procedure WriteSignedDWord(Value: Integer);
    procedure WriteQWord(Value: UInt64);
    procedure WriteDouble(Value: Double);
    procedure WriteString(const Value: string);
    procedure WriteBytes(const Value: TByteArray);
    function GetData: TByteArray;
    function ToPacket: TByteArray;
    procedure Clear;
  end;

implementation

{ ══════════════════════════════════════════════════════════════════
  TPacketReader
  ══════════════════════════════════════════════════════════════════ }

constructor TPacketReader.Create(const Data: TByteArray);
begin
  inherited Create;
  FData := Data;
  FPos := 0;
end;

function TPacketReader.ReadByte: Byte;
begin
  if FPos >= Length(FData) then
    Exit(0);
  Result := FData[FPos];
  Inc(FPos);
end;

function TPacketReader.ReadWord: Word;
begin
  if FPos + 1 >= Length(FData) then
    Exit(0);
  Result := Word(FData[FPos]) or (Word(FData[FPos + 1]) shl 8);
  Inc(FPos, 2);
end;

function TPacketReader.ReadDWord: Cardinal;
begin
  if FPos + 3 >= Length(FData) then
    Exit(0);
  Result := Cardinal(FData[FPos]) or (Cardinal(FData[FPos + 1]) shl 8)
    or (Cardinal(FData[FPos + 2]) shl 16) or (Cardinal(FData[FPos + 3]) shl 24);
  Inc(FPos, 4);
end;

function TPacketReader.ReadSignedDWord: Integer;
begin
  Result := Integer(ReadDWord);
end;

function TPacketReader.ReadQWord: UInt64;
begin
  if FPos + 7 >= Length(FData) then
    Exit(0);
  Result := UInt64(FData[FPos]) or (UInt64(FData[FPos + 1]) shl 8)
    or (UInt64(FData[FPos + 2]) shl 16) or (UInt64(FData[FPos + 3]) shl 24)
    or (UInt64(FData[FPos + 4]) shl 32) or (UInt64(FData[FPos + 5]) shl 40)
    or (UInt64(FData[FPos + 6]) shl 48) or (UInt64(FData[FPos + 7]) shl 56);
  Inc(FPos, 8);
end;

function TPacketReader.ReadDouble: Double;
var
  QW: UInt64;
begin
  QW := ReadQWord;
  Move(QW, Result, SizeOf(Double));
end;

function TPacketReader.ReadString: string;
var
  Ch: Word;
  SB: TStringBuilder;
begin
  SB := TStringBuilder.Create;
  try
    while FPos + 1 < Length(FData) do
    begin
      Ch := Word(FData[FPos]) or (Word(FData[FPos + 1]) shl 8);
      Inc(FPos, 2);
      if Ch = 0 then
        Break;
      SB.Append(Char(Ch));
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TPacketReader.ReadBytes(Count: Integer): TByteArray;
begin
  if FPos + Count > Length(FData) then
    Count := Length(FData) - FPos;
  SetLength(Result, Count);
  if Count > 0 then
  begin
    Move(FData[FPos], Result[0], Count);
    Inc(FPos, Count);
  end;
end;

procedure TPacketReader.Skip(Count: Integer);
begin
  Inc(FPos, Count);
  if FPos > Length(FData) then
    FPos := Length(FData);
end;

function TPacketReader.Remaining: Integer;
begin
  Result := Length(FData) - FPos;
end;

{ ══════════════════════════════════════════════════════════════════
  TPacketWriter
  ══════════════════════════════════════════════════════════════════ }

constructor TPacketWriter.Create;
begin
  inherited Create;
  FStream := TMemoryStream.Create;
end;

destructor TPacketWriter.Destroy;
begin
  FStream.Free;
  inherited;
end;

procedure TPacketWriter.WriteByte(Value: Byte);
begin
  FStream.Write(Value, 1);
end;

procedure TPacketWriter.WriteWord(Value: Word);
begin
  FStream.Write(Value, 2);
end;

procedure TPacketWriter.WriteDWord(Value: Cardinal);
begin
  FStream.Write(Value, 4);
end;

procedure TPacketWriter.WriteSignedDWord(Value: Integer);
begin
  FStream.Write(Value, 4);
end;

procedure TPacketWriter.WriteQWord(Value: UInt64);
begin
  FStream.Write(Value, 8);
end;

procedure TPacketWriter.WriteDouble(Value: Double);
begin
  FStream.Write(Value, 8);
end;

procedure TPacketWriter.WriteString(const Value: string);
var
  I: Integer;
  Ch: Word;
begin
  for I := 1 to Length(Value) do
  begin
    Ch := Word(Value[I]);
    FStream.Write(Ch, 2);
  end;
  Ch := 0;
  FStream.Write(Ch, 2);
end;

procedure TPacketWriter.WriteBytes(const Value: TByteArray);
begin
  if Length(Value) > 0 then
    FStream.Write(Value[0], Length(Value));
end;

function TPacketWriter.GetData: TByteArray;
begin
  SetLength(Result, FStream.Size);
  if FStream.Size > 0 then
  begin
    FStream.Position := 0;
    FStream.Read(Result[0], FStream.Size);
  end;
end;

function TPacketWriter.ToPacket: TByteArray;
var
  DataLen: Integer;
  TotalLen: Word;
begin
  DataLen := FStream.Size;
  TotalLen := Word(DataLen + 2);
  SetLength(Result, TotalLen);
  Result[0] := Byte(TotalLen and $FF);
  Result[1] := Byte(TotalLen shr 8);
  if DataLen > 0 then
  begin
    FStream.Position := 0;
    FStream.Read(Result[2], DataLen);
  end;
end;

procedure TPacketWriter.Clear;
begin
  FStream.Clear;
end;

end.
