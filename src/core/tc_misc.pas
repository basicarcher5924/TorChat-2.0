{ TorChat - Some small helper functions

  Copyright (C) 2012 Bernd Kreuss <prof7bit@gmail.com>

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.

  This code is distributed in the hope that it will be useful, but WITHOUT ANY
  WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
  FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
  details.

  A copy of the GNU General Public License is available on the World Wide Web
  at <http://www.gnu.org/copyleft/gpl.html>. You can also obtain it by writing
  to the Free Software Foundation, Inc., 59 Temple Place - Suite 330, Boston,
  MA 02111-1307, USA.
}
unit tc_misc;

{$mode objfpc}{$H+}

interface

uses
  windows,
  Sockets,
  Classes,
  SysUtils;

type
  EEndOfString = class(Exception)
  end;

function TimeSince(Start: TDateTime): Double;

{ split the string Line at the first occurrence of Sep, return the left part
  in the function result and the right part in var Line. If no separator is
  found then an EEndOfString exception is generated }
function Split(var Line: String; Sep: Char): String;

{ works like Format() but will catch exceptions at runtime }
function SF(FormatString: String; Args: array of const): String;

{ Delete a file by overwriting it }
procedure SafeDelete(AFileName: String);
{ big files are wiped in the background, wait for this before exiting }
procedure WaitForWipes(ASeconds: Integer);
{ replace a file and wipe the old version }
procedure ReplaceFile(ATempName, AFileName: String);


procedure AddPortToList(APort: DWord);
procedure RemovePortFromList(APort: DWord);

{ Test if we can open this port for listening }
function IsPortAvailable(AInterface: String; APort: DWord): Boolean;

{ format someting printable for the binary string B }
function DebugFormatBinary(B: String): String;

{ convert any line breaks to the system native format }
function LineBreaksAnyToNative(AText: String): String;

{ convert any line breaks to LF (#$0a) }
function LineBreaksAnyToLF(AText: String): String;

{ convert any line breaks to Space (#$20) }
function LineBreaksAnyToSpace(AText: String): String;

function Plain2Html(APlain: String): String;
function Html2Plain(AHtml: String): String;

function SanitizeFileName(AFileName: String): String;

procedure WriteLnF(FormatStr: String; Args: array of const);

implementation

type

  { TSafeDeleteThread }

  TSafeDeleteThread = class(TThread)
    FFileStream: TFileStream;
    constructor Create(AFileStream: TFileStream);
    procedure Execute; override;
  end;

var
  PortList: array of DWord;
  ActiveWipes: LongInt = 0;

function TimeSince(Start: TDateTime): Double;
begin
  Result := (Now - Start) * SecsPerDay;
end;

function Split(var Line: String; Sep: Char): String;
var
  P : Integer;
begin
  P := Pos(Sep, Line);
  if P > 0 then begin
    Result := LeftStr(Line, P-1);
    Line := RightStr(Line, Length(Line) - P);
  end
  else
    raise EEndOfString.Create('no more separator found');
end;

function SF(FormatString: String; Args: array of const): String;
begin
  try
    Result := Format(FormatString, Args);
  except
    // replace all % to avoid unwanted surprise in following printf()
    FormatString := StringReplace(FormatString, '%', '$', [rfReplaceAll]);
    Result := FormatString;
    WriteLnF('E Eror while formatting: "%s"', [FormatString]);
  end;
end;

procedure WipeAndDelete(AStream: TFileStream);
const
  BLOCK = 65536;
var
  B: array of Byte;
  Left: Int64;
  N: Integer;
  Name: String;
begin
  Name := AStream.FileName;
  B := nil;
  SetLength(B, BLOCK); // zero filled
  try
    Left := AStream.Size;
    AStream.Position := 0;
    while Left > 0 do begin
      N := BLOCK;
      if Left < N then N := Left;
      AStream.WriteBuffer(B[0], N);
      Dec(Left, N);
    end;
    FlushFileBuffers(AStream.Handle);
  finally
    AStream.Free;
    DeleteFile(Name);
  end;
end;

procedure SafeDelete(AFileName: String);
var
  Path, TempName: String;
  FS: TFileStream;
begin
  WriteLnF('wipe file "%s"', [AFileName]);
  if FileExists(AFileName) then begin
    Path := ExtractFileDir(AFileName);
    TempName := GetTempFileName(Path, 'delete_');
    try
      RenameFile(AFileName, TempName);
      FS := TFileStream.Create(TempName, fmOpenReadWrite);
      if FS.Size <= 65536 then
        WipeAndDelete(FS)
      else begin
        InterLockedIncrement(ActiveWipes);
        TSafeDeleteThread.Create(FS);
      end;
    except
      on E: Exception do begin
        WriteLn('E ', E.ToString, ': ', E.Message);
      end;
    end;
  end
  else
    WriteLnF('file "%s" does not exist', [AFileName]);
end;

function IsPortInList(APort: DWord): Boolean;
var
  Port: DWord;
begin
  Result := False;
  for Port in PortList do
    if Port = APort then
      exit(True);
end;

procedure AddPortToList(APort: DWord);
var
  L : Integer;
begin
  L := Length(PortList);
  SetLength(PortList, L+1);
  PortList[L] := APort;
end;

procedure RemovePortFromList(APort: DWord);
var
  P,L : Integer;
begin
  L := Length(PortList) - 1;
  for P := 0 to L do begin
    if PortList[P] = APort then begin
      PortList[P] := PortList[L];
      SetLength(PortList, L);
      break;
    end;
  end;
end;

function IsPortAvailable(AInterface: String; APort: DWord): Boolean;
var
  HSocket: Integer;
  SockAddr  : TInetSockAddr;
begin
  if IsPortInList(APort) then begin
    WriteLn(SF('I Port %d is already used by TorChat', [APort]));
    exit(False);
  end;

  Result := False;
  HSocket := Sockets.FPSocket(AF_INET, SOCK_STREAM, 0);
  if HSocket >= 0 then begin
    SockAddr.sin_family := AF_INET;
    SockAddr.sin_port := ShortHostToNet(APort);
    SockAddr.sin_addr := StrToNetAddr(AInterface);
    if fpbind(HSocket, @SockAddr, SizeOf(SockAddr)) = 0 then begin
      WriteLn(SF('Port %d is available', [APort]));
      Result := True;
    end;
    Sockets.CloseSocket(HSocket);
  end;
  if Result = False then
    WriteLn(SF('I Port %d is NOT available', [APort]));
end;

function DebugFormatBinary(B: String): String;
var
  L,I: Integer;
  C: Char;
begin
  L := Length(B);
  if L > 16 then
    B := '"' + LeftStr(B, 32) + '..." (' + IntToStr(L) + ' bytes)'
  else
    B := '"' + B + '"';
  B := StringReplace(B, #$0a, '0x0a', [rfReplaceAll]);
  B := StringReplace(B, #$0d, '0x0d', [rfReplaceAll]);
  B := StringReplace(B, #$00, '0x00', [rfReplaceAll]);
  for I := 1 to Length(B) do begin
    C := B[i];
    if not (
      (C in ['a'..'z','A'..'Z','0'..'9']) or
      (Pos(C, '"´`|;:,.!? /\_-§$%&<>()[]{}~+*#=') > 0)
    ) then
      B[i] := '?';
  end;
  Result := B;
end;

function LineBreaksAnyToNative(AText: String): String;
begin
  Result :=
    StringReplace(
    StringReplace(
    StringReplace(
    StringReplace(
    StringReplace(
    Trim(AText),
    '<br>',     #$0a, [rfReplaceAll]),
    #$0d#$0a,   #$0a, [rfReplaceAll]),
    #$0d,       #$0a, [rfReplaceAll]),
    #$0b,       #$0a, [rfReplaceAll]), // 0x0b shift-enter on windows
    #$0a, LineEnding, [rfReplaceAll]);
end;

function LineBreaksAnyToLF(AText: String): String;
begin
  Result :=
    StringReplace(
    StringReplace(
    StringReplace(
    StringReplace(
    Trim(AText),
    '<br>',     #$0a, [rfReplaceAll]),
    #$0d#$0a,   #$0a, [rfReplaceAll]),
    #$0d,       #$0a, [rfReplaceAll]),
    #$0b,       #$0a, [rfReplaceAll]); // 0x0b shift-enter on windows
end;

function LineBreaksAnyToSpace(AText: String): String;
begin
  Result := StringReplace(
    LineBreaksAnyToNative(AText),
    LineEnding, ' ', [rfReplaceAll]);
end;

function Plain2Html(APlain: String): String;
begin
  Result := StringReplace(APlain, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, LineEnding, '<br>', [rfReplaceAll]);
end;

function Html2Plain(AHtml: String): String;
begin
  Result := StringReplace(AHtml, '<br>', LineEnding, [rfReplaceAll]);
  Result := StringReplace(Result, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

function SanitizeFileName(AFileName: String): String;
const
  Reserved: array[0..21] of String = ('con','prn','aux','nul',
    'com1','com2','com3','com4','com5','com6','com7','com8','com9',
    'lpt1','lpt2','lpt3','lpt4','lpt5','lpt6','lpt7','lpt8','lpt9');
var
  C, Base, R: String;
  I: Integer;
begin
  // invisible and text direction characters could hide the real extension
  for I := $80 to $8F do
    AFileName := StringReplace(AFileName, #$E2#$80 + Chr(I), '', [rfReplaceAll]);
  for I := $A8 to $AF do
    AFileName := StringReplace(AFileName, #$E2#$80 + Chr(I), '', [rfReplaceAll]);
  for I := $A0 to $AF do
    AFileName := StringReplace(AFileName, #$E2#$81 + Chr(I), '', [rfReplaceAll]);
  AFileName := StringReplace(AFileName, #$EF#$BB#$BF, '', [rfReplaceAll]);
  Result := '';
  for I := 1 to Length(AFileName) do begin
    C := AFileName[I];
    if not (C[1] in [#0..#31, #127, '/', '\', ':', '*', '?', '"', '<', '>', '|']) then
      Result := Result + C;
  end;
  Result := Trim(Result);
  while (Length(Result) > 0) and (Result[1] = '.') do
    Delete(Result, 1, 1);
  if Length(Result) > 120 then begin // keep the extension, don't cut inside UTF-8
    C := ExtractFileExt(Result);
    if Length(C) > 20 then C := '';
    I := 120 - Length(C);
    while (I > 1) and ((Ord(Result[I + 1]) and $C0) = $80) do Dec(I);
    Result := Copy(Result, 1, I) + C;
  end;
  while (Length(Result) > 0) and (Result[Length(Result)] in ['.', ' ']) do
    SetLength(Result, Length(Result) - 1);
  Base := LowerCase(Result);
  if Pos('.', Base) > 0 then SetLength(Base, Pos('.', Base) - 1);
  for R in Reserved do
    if Trim(Base) = R then Result := '_' + Result;
  if Length(Result) = 0 then
    Result := 'unknown';
end;

procedure WriteLnF(FormatStr: String; Args: array of const);
begin
  WriteLn(SF(FormatStr, Args));
end;

{ TSafeDeleteThread }

constructor TSafeDeleteThread.Create(AFileStream: TFileStream);
begin
  FFileStream := AFileStream;
  FreeOnTerminate := True;
  Inherited Create(False);
end;

procedure TSafeDeleteThread.Execute;
begin
  try
    WipeAndDelete(FFileStream);
  except
    // disk full, access denied, ... nothing we could do about it
  end;
  InterLockedDecrement(ActiveWipes);
end;

procedure ReplaceFile(ATempName, AFileName: String);
var
  Old: String;
begin
  Old := AFileName + '.old';
  if FileExists(Old) then SafeDelete(Old);
  if FileExists(AFileName) then RenameFile(AFileName, Old);
  RenameFile(ATempName, AFileName);
  if FileExists(Old) then SafeDelete(Old);
end;

procedure WaitForWipes(ASeconds: Integer);
var
  T: TDateTime;
begin
  T := Now;
  while (ActiveWipes > 0) and (TimeSince(T) < ASeconds) do
    Sleep(20);
end;

end.
