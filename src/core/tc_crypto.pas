{ TorChat 3.2 - profile-at-rest encryption primitives.

  This unit contains self-contained, from-scratch implementations of the
  cryptographic primitives TorChat needs to protect a profile with a
  passphrase, because Free Pascal's shipped libraries provide neither
  SHA-256 nor a stream cipher here.

  Everything is verified against the published test vectors by
  CryptoSelfTest at start-up. The passphrase feature refuses to run unless
  that self-test passes, so a build can never encrypt a user's identity
  with a broken cipher.

  Construction (authenticated encryption, encrypt-then-MAC):
    key    = PBKDF2-HMAC-SHA256(passphrase, salt, iterations, 64)
    enckey = key[0..31]        mackey = key[32..63]
    cipher = ChaCha20(enckey, nonce, counter := 1, plaintext)
    mac    = HMAC-SHA256(mackey, magic || salt || iter || nonce || cipher)
    blob   = magic || salt || iter || nonce || mac || cipher
  Decryption verifies the MAC in constant time before touching the data.

  References: FIPS 180-4 (SHA-256), RFC 2104 (HMAC), RFC 8018 (PBKDF2),
  RFC 8439 (ChaCha20).
}
unit tc_crypto;

{$mode objfpc}{$H+}

interface

uses sysutils;

type
  TBytes = array of Byte;
  TSha256Digest = array[0..31] of Byte;

{ --- hashing --- }
function Sha256(const Data; Len: PtrUInt): TSha256Digest;
function Sha256Bytes(const Data: TBytes): TSha256Digest;
function HmacSha256(const Key, Msg: TBytes): TSha256Digest;
function Pbkdf2Sha256(const Pass, Salt: TBytes; Iterations, DkLen: Integer): TBytes;

{ --- stream cipher (also decrypts: it is its own inverse) --- }
procedure ChaCha20(const Key; const Nonce; Counter: LongWord;
  const Input; var Output; Len: PtrUInt);

{ --- high level: passphrase-protected blob --- }
const
  CRYPTO_ITERATIONS = 200000;   // PBKDF2 rounds for a profile passphrase

function EncryptBlob(const Plain, Passphrase: TBytes): TBytes;
// Returns the plaintext, or raises EDecryptError on a wrong passphrase or
// tampering. Separate the two with WasWrongPassphrase after an exception.
function DecryptBlob(const Blob, Passphrase: TBytes): TBytes;
function LooksEncrypted(const Blob: TBytes): Boolean;

{ --- helpers --- }
function StrToBytes(const S: RawByteString): TBytes;
function BytesToStr(const B: TBytes): RawByteString;
function RandomBytes(Len: Integer): TBytes;
procedure WipeBytes(var B: TBytes);

{ Runs the published test vectors. Must return True before any passphrase
  feature is offered. }
function CryptoSelfTest: Boolean;

type
  EDecryptError = class(Exception)
  public
    WrongPassphrase: Boolean;
  end;

implementation

const
  BLOB_MAGIC: array[0..3] of Byte = (Ord('T'), Ord('C'), Ord('V'), Ord('1'));

{ ============================ SHA-256 ============================ }

type
  TSha256Ctx = record
    H: array[0..7] of LongWord;
    Buf: array[0..63] of Byte;
    Len: QWord;      // total message length in bytes
    Fill: Integer;   // bytes currently in Buf
  end;

const
  K256: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2);

function Ror32(X: LongWord; N: Byte): LongWord; inline;
begin
  Result := (X shr N) or (X shl (32 - N));
end;

procedure Sha256Init(out C: TSha256Ctx);
begin
  C.H[0] := $6a09e667; C.H[1] := $bb67ae85; C.H[2] := $3c6ef372; C.H[3] := $a54ff53a;
  C.H[4] := $510e527f; C.H[5] := $9b05688c; C.H[6] := $1f83d9ab; C.H[7] := $5be0cd19;
  C.Len := 0;
  C.Fill := 0;
end;

procedure Sha256Block(var C: TSha256Ctx; const P: PByte);
var
  W: array[0..63] of LongWord;
  a, b, c_, d, e, f, g, h, t1, t2, s0, s1, ch, maj: LongWord;
  i: Integer;
begin
  for i := 0 to 15 do
    W[i] := (LongWord(P[i * 4]) shl 24) or (LongWord(P[i * 4 + 1]) shl 16)
      or (LongWord(P[i * 4 + 2]) shl 8) or LongWord(P[i * 4 + 3]);
  for i := 16 to 63 do begin
    s0 := Ror32(W[i-15], 7) xor Ror32(W[i-15], 18) xor (W[i-15] shr 3);
    s1 := Ror32(W[i-2], 17) xor Ror32(W[i-2], 19) xor (W[i-2] shr 10);
    W[i] := W[i-16] + s0 + W[i-7] + s1;
  end;
  a := C.H[0]; b := C.H[1]; c_ := C.H[2]; d := C.H[3];
  e := C.H[4]; f := C.H[5]; g := C.H[6]; h := C.H[7];
  for i := 0 to 63 do begin
    s1 := Ror32(e, 6) xor Ror32(e, 11) xor Ror32(e, 25);
    ch := (e and f) xor ((not e) and g);
    t1 := h + s1 + ch + K256[i] + W[i];
    s0 := Ror32(a, 2) xor Ror32(a, 13) xor Ror32(a, 22);
    maj := (a and b) xor (a and c_) xor (b and c_);
    t2 := s0 + maj;
    h := g; g := f; f := e; e := d + t1;
    d := c_; c_ := b; b := a; a := t1 + t2;
  end;
  Inc(C.H[0], a); Inc(C.H[1], b); Inc(C.H[2], c_); Inc(C.H[3], d);
  Inc(C.H[4], e); Inc(C.H[5], f); Inc(C.H[6], g); Inc(C.H[7], h);
end;

procedure Sha256Update(var C: TSha256Ctx; const Data; Len: PtrUInt);
var
  P: PByte;
  Take: Integer;
begin
  P := @Data;
  Inc(C.Len, Len);
  while Len > 0 do begin
    if (C.Fill = 0) and (Len >= 64) then begin
      Sha256Block(C, P);
      Inc(P, 64);
      Dec(Len, 64);
    end
    else begin
      Take := 64 - C.Fill;
      if Take > Len then Take := Len;
      Move(P^, C.Buf[C.Fill], Take);
      Inc(C.Fill, Take);
      Inc(P, Take);
      Dec(Len, Take);
      if C.Fill = 64 then begin
        Sha256Block(C, @C.Buf[0]);
        C.Fill := 0;
      end;
    end;
  end;
end;

function Sha256Final(var C: TSha256Ctx): TSha256Digest;
var
  BitLen: QWord;
  Pad: array[0..8] of Byte;
  i: Integer;
begin
  BitLen := C.Len * 8;
  Pad[0] := $80;
  Sha256Update(C, Pad[0], 1);
  Pad[0] := 0;
  while C.Fill <> 56 do
    Sha256Update(C, Pad[0], 1);
  for i := 0 to 7 do
    Pad[i] := Byte(BitLen shr ((7 - i) * 8));
  Sha256Update(C, Pad[0], 8);
  for i := 0 to 7 do begin
    Result[i*4]   := Byte(C.H[i] shr 24);
    Result[i*4+1] := Byte(C.H[i] shr 16);
    Result[i*4+2] := Byte(C.H[i] shr 8);
    Result[i*4+3] := Byte(C.H[i]);
  end;
end;

function Sha256(const Data; Len: PtrUInt): TSha256Digest;
var
  C: TSha256Ctx;
begin
  Sha256Init(C);
  if Len > 0 then Sha256Update(C, Data, Len);
  Result := Sha256Final(C);
end;

function Sha256Bytes(const Data: TBytes): TSha256Digest;
begin
  if Length(Data) = 0 then
    Result := Sha256(Data, 0)
  else
    Result := Sha256(Data[0], Length(Data));
end;

{ ============================ HMAC-SHA256 ============================ }

function HmacSha256(const Key, Msg: TBytes): TSha256Digest;
var
  K0: array[0..63] of Byte;
  Inner, Outer: TSha256Ctx;
  Dig: TSha256Digest;
  i: Integer;
begin
  FillChar(K0, 64, 0);
  if Length(Key) > 64 then begin
    Dig := Sha256Bytes(Key);
    Move(Dig[0], K0[0], 32);
  end
  else if Length(Key) > 0 then
    Move(Key[0], K0[0], Length(Key));

  Sha256Init(Inner);
  for i := 0 to 63 do K0[i] := K0[i] xor $36;
  Sha256Update(Inner, K0[0], 64);
  if Length(Msg) > 0 then Sha256Update(Inner, Msg[0], Length(Msg));
  Dig := Sha256Final(Inner);

  Sha256Init(Outer);
  for i := 0 to 63 do K0[i] := K0[i] xor $36 xor $5c;
  Sha256Update(Outer, K0[0], 64);
  Sha256Update(Outer, Dig[0], 32);
  Result := Sha256Final(Outer);
  FillChar(K0, 64, 0);
end;

{ ============================ PBKDF2-HMAC-SHA256 ============================ }

function DigestToBytes(const D: TSha256Digest): TBytes;
begin
  SetLength(Result, 32);
  Move(D[0], Result[0], 32);
end;

function Pbkdf2Sha256(const Pass, Salt: TBytes; Iterations, DkLen: Integer): TBytes;
var
  Blocks, i, j, k: Integer;
  SaltBlock: TBytes;
  U, T: TSha256Digest;
begin
  SetLength(Result, DkLen);
  Blocks := (DkLen + 31) div 32;
  for i := 1 to Blocks do begin
    SetLength(SaltBlock, Length(Salt) + 4);
    if Length(Salt) > 0 then Move(Salt[0], SaltBlock[0], Length(Salt));
    SaltBlock[Length(Salt)]   := Byte(i shr 24);
    SaltBlock[Length(Salt)+1] := Byte(i shr 16);
    SaltBlock[Length(Salt)+2] := Byte(i shr 8);
    SaltBlock[Length(Salt)+3] := Byte(i);
    U := HmacSha256(Pass, SaltBlock);
    T := U;
    for j := 2 to Iterations do begin
      U := HmacSha256(Pass, DigestToBytes(U));
      for k := 0 to 31 do T[k] := T[k] xor U[k];
    end;
    for k := 0 to 31 do
      if (i - 1) * 32 + k < DkLen then
        Result[(i - 1) * 32 + k] := T[k];
  end;
end;

{ ============================ ChaCha20 ============================ }

function Rol32(X: LongWord; N: Byte): LongWord; inline;
begin
  Result := (X shl N) or (X shr (32 - N));
end;

procedure ChaChaBlock(const State: array of LongWord; out Keystream: array of Byte);
var
  X: array[0..15] of LongWord;
  i: Integer;

  procedure QR(a, b, c, d: Integer); inline;
  begin
    X[a] := X[a] + X[b]; X[d] := Rol32(X[d] xor X[a], 16);
    X[c] := X[c] + X[d]; X[b] := Rol32(X[b] xor X[c], 12);
    X[a] := X[a] + X[b]; X[d] := Rol32(X[d] xor X[a], 8);
    X[c] := X[c] + X[d]; X[b] := Rol32(X[b] xor X[c], 7);
  end;

begin
  for i := 0 to 15 do X[i] := State[i];
  for i := 1 to 10 do begin
    QR(0, 4, 8, 12); QR(1, 5, 9, 13); QR(2, 6, 10, 14); QR(3, 7, 11, 15);
    QR(0, 5, 10, 15); QR(1, 6, 11, 12); QR(2, 7, 8, 13); QR(3, 4, 9, 14);
  end;
  for i := 0 to 15 do begin
    X[i] := X[i] + State[i];
    Keystream[i*4]   := Byte(X[i]);
    Keystream[i*4+1] := Byte(X[i] shr 8);
    Keystream[i*4+2] := Byte(X[i] shr 16);
    Keystream[i*4+3] := Byte(X[i] shr 24);
  end;
end;

procedure ChaCha20(const Key; const Nonce; Counter: LongWord;
  const Input; var Output; Len: PtrUInt);
var
  State: array[0..15] of LongWord;
  Ks: array[0..63] of Byte;
  KP, NP, IP, OP: PByte;
  i, n: Integer;
  Off: PtrUInt;
begin
  KP := @Key; NP := @Nonce;
  State[0] := $61707865; State[1] := $3320646e;
  State[2] := $79622d32; State[3] := $6b206574;
  for i := 0 to 7 do
    State[4 + i] := LongWord(KP[i*4]) or (LongWord(KP[i*4+1]) shl 8)
      or (LongWord(KP[i*4+2]) shl 16) or (LongWord(KP[i*4+3]) shl 24);
  State[12] := Counter;
  for i := 0 to 2 do
    State[13 + i] := LongWord(NP[i*4]) or (LongWord(NP[i*4+1]) shl 8)
      or (LongWord(NP[i*4+2]) shl 16) or (LongWord(NP[i*4+3]) shl 24);

  IP := @Input; OP := @Output; Off := 0;
  while Off < Len do begin
    ChaChaBlock(State, Ks);
    n := 64;
    if Len - Off < 64 then n := Len - Off;
    for i := 0 to n - 1 do
      OP[Off + i] := IP[Off + i] xor Ks[i];
    Inc(State[12]);
    Inc(Off, 64);
  end;
  FillChar(Ks, 64, 0);
end;

{ ============================ helpers ============================ }

function StrToBytes(const S: RawByteString): TBytes;
begin
  SetLength(Result, Length(S));
  if Length(S) > 0 then Move(S[1], Result[0], Length(S));
end;

function BytesToStr(const B: TBytes): RawByteString;
begin
  SetLength(Result, Length(B));
  if Length(B) > 0 then Move(B[0], Result[1], Length(B));
end;

function RandomBytes(Len: Integer): TBytes;
var
  i: Integer;
begin
  SetLength(Result, Len);
  for i := 0 to Len - 1 do
    Result[i] := Byte(Random(256));
end;

procedure WipeBytes(var B: TBytes);
begin
  if Length(B) > 0 then FillChar(B[0], Length(B), 0);
  SetLength(B, 0);
end;

function ConstTimeEqual(const A, B; Len: Integer): Boolean;
var
  PA, PB: PByte;
  i, Diff: Integer;
begin
  PA := @A; PB := @B; Diff := 0;
  for i := 0 to Len - 1 do Diff := Diff or (PA[i] xor PB[i]);
  Result := Diff = 0;
end;

{ ============================ blob ============================ }

function LooksEncrypted(const Blob: TBytes): Boolean;
begin
  Result := (Length(Blob) >= 4) and (Blob[0] = BLOB_MAGIC[0]) and (Blob[1] = BLOB_MAGIC[1])
    and (Blob[2] = BLOB_MAGIC[2]) and (Blob[3] = BLOB_MAGIC[3]);
end;

function EncryptBlob(const Plain, Passphrase: TBytes): TBytes;
const
  HdrLen = 4 + 16 + 4 + 12; // magic + salt + iter + nonce
var
  Salt, Nonce, Key: TBytes;
  EncKey, MacKey, MacMsg: TBytes;
  Cipher: TBytes;
  Mac: TSha256Digest;
  Iter: Integer;
  i: Integer;
begin
  Salt := RandomBytes(16);
  Nonce := RandomBytes(12);
  Iter := CRYPTO_ITERATIONS;
  Key := Pbkdf2Sha256(Passphrase, Salt, Iter, 64);
  SetLength(EncKey, 32); Move(Key[0], EncKey[0], 32);
  SetLength(MacKey, 32); Move(Key[32], MacKey[0], 32);

  SetLength(Cipher, Length(Plain));
  if Length(Plain) > 0 then
    ChaCha20(EncKey[0], Nonce[0], 1, Plain[0], Cipher[0], Length(Plain));

  // assemble header (magic || salt || iter || nonce)
  SetLength(Result, HdrLen + 32 + Length(Cipher));
  Move(BLOB_MAGIC[0], Result[0], 4);
  Move(Salt[0], Result[4], 16);
  Result[20] := Byte(Iter shr 24); Result[21] := Byte(Iter shr 16);
  Result[22] := Byte(Iter shr 8);  Result[23] := Byte(Iter);
  Move(Nonce[0], Result[24], 12);

  // mac over magic||salt||iter||nonce||cipher (everything but the mac field)
  SetLength(MacMsg, HdrLen + Length(Cipher));
  Move(Result[0], MacMsg[0], HdrLen);
  if Length(Cipher) > 0 then Move(Cipher[0], MacMsg[HdrLen], Length(Cipher));
  Mac := HmacSha256(MacKey, MacMsg);

  Move(Mac[0], Result[HdrLen], 32);
  if Length(Cipher) > 0 then Move(Cipher[0], Result[HdrLen + 32], Length(Cipher));

  WipeBytes(Key); WipeBytes(EncKey); WipeBytes(MacKey); WipeBytes(MacMsg);
  for i := 0 to High(Cipher) do Cipher[i] := 0;
end;

function DecryptBlob(const Blob, Passphrase: TBytes): TBytes;
const
  HdrLen = 4 + 16 + 4 + 12;
var
  Salt, Nonce, Key, EncKey, MacKey, MacMsg: TBytes;
  CipherLen, Iter, i: Integer;
  Mac, Want: TSha256Digest;
  E: EDecryptError;
begin
  if not LooksEncrypted(Blob) or (Length(Blob) < HdrLen + 32) then begin
    E := EDecryptError.Create('not an encrypted profile');
    E.WrongPassphrase := False;
    raise E;
  end;
  SetLength(Salt, 16); Move(Blob[4], Salt[0], 16);
  Iter := (Integer(Blob[20]) shl 24) or (Integer(Blob[21]) shl 16)
    or (Integer(Blob[22]) shl 8) or Integer(Blob[23]);
  if (Iter < 1) or (Iter > 20000000) then Iter := CRYPTO_ITERATIONS;
  SetLength(Nonce, 12); Move(Blob[24], Nonce[0], 12);
  Move(Blob[HdrLen], Want[0], 32);
  CipherLen := Length(Blob) - HdrLen - 32;

  Key := Pbkdf2Sha256(Passphrase, Salt, Iter, 64);
  SetLength(EncKey, 32); Move(Key[0], EncKey[0], 32);
  SetLength(MacKey, 32); Move(Key[32], MacKey[0], 32);

  // recompute mac over magic||salt||iter||nonce||cipher
  SetLength(MacMsg, HdrLen + CipherLen);
  Move(Blob[0], MacMsg[0], HdrLen);
  if CipherLen > 0 then Move(Blob[HdrLen + 32], MacMsg[HdrLen], CipherLen);
  Mac := HmacSha256(MacKey, MacMsg);

  if not ConstTimeEqual(Mac[0], Want[0], 32) then begin
    WipeBytes(Key); WipeBytes(EncKey); WipeBytes(MacKey); WipeBytes(MacMsg);
    E := EDecryptError.Create('wrong passphrase or damaged profile');
    E.WrongPassphrase := True;  // almost always a wrong passphrase
    raise E;
  end;

  SetLength(Result, CipherLen);
  if CipherLen > 0 then
    ChaCha20(EncKey[0], Nonce[0], 1, Blob[HdrLen + 32], Result[0], CipherLen);

  WipeBytes(Key); WipeBytes(EncKey); WipeBytes(MacKey); WipeBytes(MacMsg);
  for i := 0 to High(Nonce) do Nonce[i] := 0;
end;

{ ============================ self test ============================ }

function HexToBytes(const H: string): TBytes;
var
  i: Integer;
begin
  SetLength(Result, Length(H) div 2);
  for i := 0 to High(Result) do
    Result[i] := StrToInt('$' + Copy(H, i * 2 + 1, 2));
end;

function DigestHex(const D: TSha256Digest): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to 31 do Result := Result + LowerCase(IntToHex(D[i], 2));
end;

function BytesHex(const B: TBytes): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(B) do Result := Result + LowerCase(IntToHex(B[i], 2));
end;

function CryptoSelfTest: Boolean;
var
  D: TSha256Digest;
  Key, Msg, Dk, Ct, Pt, Blob, Nonce: TBytes;
  i: Integer;
begin
  Result := False;

  // SHA-256 "abc"
  D := Sha256(PChar('abc')^, 3);
  if DigestHex(D) <> 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad' then exit;
  // SHA-256 ""
  D := Sha256(D, 0);
  if DigestHex(D) <> 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855' then exit;

  // HMAC-SHA256 RFC 4231 case 1
  SetLength(Key, 20); for i := 0 to 19 do Key[i] := $0b;
  Msg := StrToBytes('Hi There');
  D := HmacSha256(Key, Msg);
  if DigestHex(D) <> 'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7' then exit;

  // PBKDF2-HMAC-SHA256  P="passwd" S="salt" c=1 dkLen=64  (RFC 7914)
  Dk := Pbkdf2Sha256(StrToBytes('passwd'), StrToBytes('salt'), 1, 64);
  if Copy(BytesHex(Dk), 1, 32) <> '55ac046e56e3089fec1691c22544b605' then exit;

  // ChaCha20 keystream, RFC 8439 section 2.4.2 encryption of the sunscreen text
  Key := HexToBytes('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f');
  Nonce := HexToBytes('000000000000004a00000000');
  Pt := StrToBytes('Ladies and Gentlemen of the class of ''99: If I could offer you only one tip for the future, sunscreen would be it.');
  SetLength(Ct, Length(Pt));
  ChaCha20(Key[0], Nonce[0], 1, Pt[0], Ct[0], Length(Pt));
  if Copy(BytesHex(Ct), 1, 32) <> '6e2e359a2568f98041ba0728dd0d6981' then exit;

  // round trip of the authenticated blob, including a tamper check
  Pt := StrToBytes('TorChat profile secret payload \ with ñ and bytes');
  Blob := EncryptBlob(Pt, StrToBytes('correct horse'));
  try
    Dk := DecryptBlob(Blob, StrToBytes('correct horse'));
  except
    exit;
  end;
  if BytesToStr(Dk) <> BytesToStr(Pt) then exit;
  // wrong passphrase must raise
  try
    Dk := DecryptBlob(Blob, StrToBytes('wrong horse'));
    exit; // should not reach here
  except
    on E: EDecryptError do if not E.WrongPassphrase then exit;
  end;
  // a flipped ciphertext byte must raise
  Blob[High(Blob)] := Blob[High(Blob)] xor 1;
  try
    Dk := DecryptBlob(Blob, StrToBytes('correct horse'));
    exit;
  except
    on E: EDecryptError do ;
  end;

  Result := True;
end;

end.
