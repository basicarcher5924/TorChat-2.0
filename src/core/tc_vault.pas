{ TorChat 3.2 - profile vault (passphrase protection at rest).

  The vault encrypts the identity- and content-bearing files of a profile
  while TorChat is closed, and decrypts them when it is opened, after the
  user types the passphrase. It is a "locked when closed" model, the same
  idea as an encrypted container you unlock to use: while TorChat runs the
  plaintext has to be on disk because the bundled Tor reads its key from a
  file. This protects a seized or stolen computer when TorChat is not
  running; it is not, and is never presented as, protection against someone
  who already controls the machine while TorChat is open.

  Safety ordering avoids ever losing an identity:
    lock:   write <file>.tcv, verify it decrypts to the same bytes, only
            then overwrite and delete the plaintext.
    unlock: decrypt every .tcv first (a wrong passphrase fails the MAC and
            nothing is written), then write the plaintext, only then
            delete the .tcv files.
}
unit tc_vault;

{$mode objfpc}{$H+}

interface

uses sysutils, classes, tc_crypto;

var
  VaultPass: TBytes;       // the live passphrase for this session, if any
  VaultHasPass: Boolean = False;
  CryptoOK: Boolean = False;  // the crypto self-test passed at start-up
  PanicRequested: Boolean = False;

function VaultSensitiveFiles(const DataDir: String): TStringList;
function VaultIsLocked(const DataDir: String): Boolean;
// Decrypts every .tcv using Pass. Returns false (and changes nothing) when
// the passphrase is wrong or a file is damaged.
function VaultUnlock(const DataDir: String; const Pass: TBytes): Boolean;
// Encrypts the sensitive files with Pass and removes the plaintext.
procedure VaultLock(const DataDir: String; const Pass: TBytes);

procedure SecureDeleteFile(const FileName: String);
procedure SecureWipeDir(const DataDir: String);

function ReadFileBytes(const FileName: String): TBytes;
procedure WriteFileBytes(const FileName: String; const Data: TBytes);

implementation

const
  VAULT_EXT = '.tcv';

function ReadFileBytes(const FileName: String): TBytes;
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then F.ReadBuffer(Result[0], F.Size);
  finally
    F.Free;
  end;
end;

procedure WriteFileBytes(const FileName: String; const Data: TBytes);
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Data) > 0 then F.WriteBuffer(Data[0], Length(Data));
  finally
    F.Free;
  end;
end;

procedure SecureDeleteFile(const FileName: String);
var
  F: TFileStream;
  Buf: array[0..4095] of Byte;
  Left, Take: Int64;
begin
  if not FileExists(FileName) then exit;
  try
    F := TFileStream.Create(FileName, fmOpenWrite or fmShareDenyNone);
    try
      Left := F.Size;
      FillChar(Buf, SizeOf(Buf), 0);
      F.Position := 0;
      while Left > 0 do begin
        Take := SizeOf(Buf);
        if Take > Left then Take := Left;
        F.WriteBuffer(Buf, Take);
        Dec(Left, Take);
      end;
    finally
      F.Free;
    end;
  except
    // best effort: still delete below
  end;
  DeleteFile(FileName);
end;

function VaultSensitiveFiles(const DataDir: String): TStringList;
var
  Info: TSearchRec;
begin
  Result := TStringList.Create;
  // fixed files
  Result.Add(ConcatPaths([DataDir, 'config.json']));
  Result.Add(ConcatPaths([DataDir, 'buddylist.json']));
  Result.Add(ConcatPaths([DataDir, 'tor', 'hidden_service_v3', 'hs_ed25519_secret_key']));
  Result.Add(ConcatPaths([DataDir, 'tor', 'hidden_service_v3', 'hostname']));
  // every chat log and every offline-message spool
  if FindFirst(ConcatPaths([DataDir, '*.log']), faAnyFile, Info) = 0 then begin
    repeat
      if (Info.Attr and faDirectory) = 0 then
        Result.Add(ConcatPaths([DataDir, Info.Name]));
    until FindNext(Info) <> 0;
    FindClose(Info);
  end;
  if FindFirst(ConcatPaths([DataDir, '*_offline.json']), faAnyFile, Info) = 0 then begin
    repeat
      if (Info.Attr and faDirectory) = 0 then
        Result.Add(ConcatPaths([DataDir, Info.Name]));
    until FindNext(Info) <> 0;
    FindClose(Info);
  end;
end;

function VaultIsLocked(const DataDir: String): Boolean;
begin
  // the identity key is the thing that always exists; if its .tcv is present
  // and the plaintext is gone, the profile is locked.
  Result := FileExists(ConcatPaths([DataDir, 'tor', 'hidden_service_v3',
    'hs_ed25519_secret_key' + VAULT_EXT]));
end;

function ListVaultFiles(const DataDir: String): TStringList;
var
  Acc: TStringList;

  procedure Scan(const Dir: String);
  var
    Info: TSearchRec;
    Full: String;
  begin
    if FindFirst(ConcatPaths([Dir, '*']), faAnyFile or faDirectory, Info) = 0 then begin
      repeat
        if (Info.Name = '.') or (Info.Name = '..') then continue;
        Full := ConcatPaths([Dir, Info.Name]);
        if (Info.Attr and faDirectory) <> 0 then
          Scan(Full)
        else if LowerCase(ExtractFileExt(Info.Name)) = VAULT_EXT then
          Acc.Add(Full);
      until FindNext(Info) <> 0;
      FindClose(Info);
    end;
  end;

begin
  Acc := TStringList.Create;
  Scan(DataDir);
  Result := Acc;
end;

function VaultUnlock(const DataDir: String; const Pass: TBytes): Boolean;
var
  Files: TStringList;
  Plains: array of TBytes;
  i, j: Integer;
  Enc: TBytes;
begin
  Result := False;
  Files := ListVaultFiles(DataDir);
  try
    SetLength(Plains, Files.Count);
    // phase 1: decrypt everything in memory; abort on the first failure
    for i := 0 to Files.Count - 1 do begin
      Enc := ReadFileBytes(Files[i]);
      try
        Plains[i] := DecryptBlob(Enc, Pass);
      except
        on E: EDecryptError do begin
          for j := 0 to High(Plains) do WipeBytes(Plains[j]);
          exit; // wrong passphrase or damage: nothing written, profile intact
        end;
      end;
    end;
    // phase 2: all good - write plaintext, then drop the .tcv files
    for i := 0 to Files.Count - 1 do
      WriteFileBytes(Copy(Files[i], 1, Length(Files[i]) - Length(VAULT_EXT)), Plains[i]);
    for i := 0 to Files.Count - 1 do
      DeleteFile(Files[i]);
    for i := 0 to High(Plains) do WipeBytes(Plains[i]);
    Result := True;
  finally
    Files.Free;
  end;
end;

procedure VaultLock(const DataDir: String; const Pass: TBytes);
var
  Files: TStringList;
  i: Integer;
  Plain, Enc, Check: TBytes;
  Ok: Boolean;
begin
  Files := VaultSensitiveFiles(DataDir);
  try
    for i := 0 to Files.Count - 1 do begin
      if not FileExists(Files[i]) then continue;
      Plain := ReadFileBytes(Files[i]);
      Enc := EncryptBlob(Plain, Pass);
      WriteFileBytes(Files[i] + VAULT_EXT, Enc);
      // verify the .tcv decrypts back to the same bytes before deleting plain
      Ok := False;
      try
        Check := DecryptBlob(Enc, Pass);
        Ok := (Length(Check) = Length(Plain))
          and ((Length(Plain) = 0) or CompareMem(@Check[0], @Plain[0], Length(Plain)));
        WipeBytes(Check);
      except
        Ok := False;
      end;
      if Ok then
        SecureDeleteFile(Files[i])
      else
        DeleteFile(Files[i] + VAULT_EXT); // give up on this one, keep plaintext
      WipeBytes(Plain);
    end;
  finally
    Files.Free;
  end;
end;

procedure SecureWipeDir(const DataDir: String);
  procedure Scan(const Dir: String);
  var
    Info: TSearchRec;
    Full: String;
  begin
    if FindFirst(ConcatPaths([Dir, '*']), faAnyFile or faDirectory, Info) = 0 then begin
      repeat
        if (Info.Name = '.') or (Info.Name = '..') then continue;
        Full := ConcatPaths([Dir, Info.Name]);
        if (Info.Attr and faDirectory) <> 0 then begin
          Scan(Full);
          RemoveDir(Full);
        end
        else
          SecureDeleteFile(Full);
      until FindNext(Info) <> 0;
      FindClose(Info);
    end;
  end;
begin
  Scan(DataDir);
  RemoveDir(DataDir);
end;

end.
