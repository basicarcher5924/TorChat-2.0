{ TorChat - version 3 onion addresses (56 characters) and secure random

  address = base32(PUBKEY[32] | CHECKSUM[2] | VERSION[1])
  CHECKSUM = SHA3-256(".onion checksum" | PUBKEY | VERSION)[:2]

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.
}
unit tc_onion;

{$mode objfpc}{$H+}
{$R-}{$Q-}

interface

const
  ONION_LENGTH = 56;

{ strip blanks, scheme and the .onion suffix from something the user pasted }
function NormalizeOnionName(AName: String): String;
function OnionCharsOK(const AName: String): Boolean;
{ length, alphabet, version and checksum }
function IsValidOnionName(const AName: String): Boolean;
{ hex string made from operating system randomness }
function SecureRandomHex(ABytes: Integer): String;

implementation

uses
  SysUtils;

function RtlGenRandom(Buf: Pointer; Len: LongWord): ByteBool; stdcall;
  external 'advapi32.dll' name 'SystemFunction036';

const
  ALPHABET = 'abcdefghijklmnopqrstuvwxyz234567';

  RC: array[0..23] of QWord = (
    QWord($0000000000000001), QWord($0000000000008082), QWord($800000000000808A),
    QWord($8000000080008000), QWord($000000000000808B), QWord($0000000080000001),
    QWord($8000000080008081), QWord($8000000000008009), QWord($000000000000008A),
    QWord($0000000000000088), QWord($0000000080008009), QWord($000000008000000A),
    QWord($000000008000808B), QWord($800000000000008B), QWord($8000000000008089),
    QWord($8000000000008003), QWord($8000000000008002), QWord($8000000000000080),
    QWord($000000000000800A), QWord($800000008000000A), QWord($8000000080008081),
    QWord($8000000000008080), QWord($0000000080000001), QWord($8000000080008008));
  ROT: array[0..23] of Byte = (
    1,3,6,10,15,21,28,36,45,55,2,14,27,41,56,8,25,43,62,18,39,61,20,44);
  PIL: array[0..23] of Byte = (
    10,7,11,17,18,3,5,16,8,21,24,4,15,23,19,13,12,2,20,14,22,9,6,1);

type
  TState = array[0..24] of QWord;
  TDigest = array[0..31] of Byte;

procedure KeccakF(var A: TState);
var
  R, I, J: Integer;
  C: array[0..4] of QWord;
  T, B: QWord;
begin
  for R := 0 to 23 do begin
    for I := 0 to 4 do
      C[I] := A[I] xor A[I+5] xor A[I+10] xor A[I+15] xor A[I+20];
    for I := 0 to 4 do begin
      T := C[(I+4) mod 5] xor RolQWord(C[(I+1) mod 5], 1);
      for J := 0 to 4 do
        A[J*5+I] := A[J*5+I] xor T;
    end;
    T := A[1];
    for I := 0 to 23 do begin
      B := A[PIL[I]];
      A[PIL[I]] := RolQWord(T, ROT[I]);
      T := B;
    end;
    for J := 0 to 4 do begin
      for I := 0 to 4 do C[I] := A[J*5+I];
      for I := 0 to 4 do
        A[J*5+I] := C[I] xor ((not C[(I+1) mod 5]) and C[(I+2) mod 5]);
    end;
    A[0] := A[0] xor RC[R];
  end;
end;

{ only for messages shorter than one block, this is all we need }
function Sha3_256Short(const M: RawByteString): TDigest;
var
  A: TState;
  P: PByte;
  I: Integer;
begin
  Assert(Length(M) < 135);
  FillChar(A, SizeOf(A), 0);
  P := @A;
  for I := 1 to Length(M) do P[I-1] := Ord(M[I]);
  P[Length(M)] := $06;
  P[135] := P[135] xor $80;
  KeccakF(A);
  Move(A, Result, SizeOf(Result));
end;

function NormalizeOnionName(AName: String): String;
var
  I: Integer;
  C: Char;
begin
  AName := LowerCase(AName);
  Result := '';
  for C in AName do
    if C > ' ' then Result := Result + C;
  I := Pos('://', Result);
  if I > 0 then Delete(Result, 1, I + 2);
  if Pos('torchat:', Result) = 1 then Delete(Result, 1, 8);
  I := Pos('.onion', Result);
  if I > 0 then SetLength(Result, I - 1);
end;

function OnionCharsOK(const AName: String): Boolean;
var
  C: Char;
begin
  Result := False;
  for C in AName do
    if Pos(C, ALPHABET) = 0 then exit;
  Result := True;
end;

function IsValidOnionName(const AName: String): Boolean;
var
  Raw: array[0..34] of Byte;
  Bits, NBits: LongWord;
  I, N: Integer;
  M: RawByteString;
  D: TDigest;
begin
  Result := False;
  if (Length(AName) <> ONION_LENGTH) or not OnionCharsOK(AName) then exit;
  Bits := 0; NBits := 0; N := 0;
  for I := 1 to ONION_LENGTH do begin
    Bits := ((Bits shl 5) or LongWord(Pos(AName[I], ALPHABET) - 1)) and $FFFF;
    Inc(NBits, 5);
    if NBits >= 8 then begin
      Dec(NBits, 8);
      Raw[N] := (Bits shr NBits) and $FF;
      Inc(N);
    end;
  end;
  if Raw[34] <> 3 then exit;
  M := '.onion checksum';
  SetLength(M, 15 + 33);
  Move(Raw[0], M[16], 32);
  M[48] := #3;
  D := Sha3_256Short(M);
  Result := (D[0] = Raw[32]) and (D[1] = Raw[33]);
end;

function SecureRandomHex(ABytes: Integer): String;
var
  B: array of Byte;
  I: Integer;
begin
  B := nil;
  SetLength(B, ABytes);
  if not RtlGenRandom(@B[0], ABytes) then
    raise Exception.Create('no secure random source');
  Result := '';
  for I := 0 to ABytes - 1 do
    Result := Result + LowerCase(HexStr(B[I], 2));
end;

end.
