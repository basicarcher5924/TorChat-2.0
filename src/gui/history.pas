{ TorChat - queued offline messages and (optional) logging of conversations.
  License: GPL version 3 or later }
unit history;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tc_interface;

function OfflineCount(ABuddy: IBuddy): Integer;
procedure OfflineAdd(ABuddy: IBuddy; const AText: String);
function OfflineText(ABuddy: IBuddy): String;
procedure OfflineClear(ABuddy: IBuddy);
{ try to send all of them, returns the number of messages sent }
function OfflineSend(ABuddy: IBuddy): Integer;

function LogFileName(ABuddy: IBuddy): String;
function LogIsActive(ABuddy: IBuddy): Boolean;
function LogExists(ABuddy: IBuddy): Boolean;
procedure LogActivate(ABuddy: IBuddy; AActive: Boolean);
procedure LogDelete(ABuddy: IBuddy);
procedure LogWrite(ABuddy: IBuddy; const ALine: String);

function ChatTimer(ABuddy: IBuddy): Integer;
procedure SetChatTimer(ABuddy: IBuddy; ASeconds: Integer);

{ requests that the other side has not yet received }
function DestroyPending(ABuddy: IBuddy): Boolean;
procedure SetDestroyPending(ABuddy: IBuddy; AValue: Boolean);
function TimerPending(ABuddy: IBuddy): Boolean;
procedure SetTimerPending(ABuddy: IBuddy; AValue: Boolean);

{ delete everything that was written or is waiting to be sent }
procedure DestroyFiles(ABuddy: IBuddy);

{ remove everything we know about this buddy from the disk }
procedure ForgetBuddy(ABuddy: IBuddy);

implementation

uses
  fpjson, jsonparser, tc_misc, language;

function OfflineFile(ABuddy: IBuddy): String;
begin
  Result := ConcatPaths([ABuddy.Client.Config.DataDir, ABuddy.ID + '_offline.json']);
end;

function OfflineLoad(ABuddy: IBuddy): TJSONArray;
var
  L: TStringList;
  D: TJSONData = nil;
begin
  Result := nil;
  if FileExists(OfflineFile(ABuddy)) then begin
    L := TStringList.Create;
    try
      try
        L.LoadFromFile(OfflineFile(ABuddy));
        D := GetJSON(L.Text);
        if D is TJSONArray then Result := TJSONArray(D) else D.Free;
      except
        Result := nil;
      end;
    finally
      L.Free;
    end;
  end;
  if not Assigned(Result) then Result := TJSONArray.Create;
end;

procedure OfflineSave(ABuddy: IBuddy; AList: TJSONArray);
var
  F: TFileStream;
  Data, Temp: String;
begin
  if AList.Count = 0 then begin
    if FileExists(OfflineFile(ABuddy)) then SafeDelete(OfflineFile(ABuddy));
    exit;
  end;
  Data := AList.AsJSON;
  Temp := OfflineFile(ABuddy) + '.tmp';
  F := TFileStream.Create(Temp, fmCreate);
  try
    F.WriteBuffer(Data[1], Length(Data));
  finally
    F.Free;
  end;
  ReplaceFile(Temp, OfflineFile(ABuddy));
end;

function OfflineCount(ABuddy: IBuddy): Integer;
var
  A: TJSONArray;
begin
  if not FileExists(OfflineFile(ABuddy)) then exit(0);
  A := OfflineLoad(ABuddy);
  Result := A.Count;
  A.Free;
end;

procedure OfflineAdd(ABuddy: IBuddy; const AText: String);
var
  A: TJSONArray;
begin
  A := OfflineLoad(ABuddy);
  try
    A.Add(AText);
    OfflineSave(ABuddy, A);
  finally
    A.Free;
  end;
end;

function OfflineText(ABuddy: IBuddy): String;
var
  A: TJSONArray;
  I: Integer;
begin
  Result := '';
  A := OfflineLoad(ABuddy);
  for I := 0 to A.Count - 1 do
    Result := Result + A.Strings[I] + LineEnding;
  A.Free;
end;

procedure OfflineClear(ABuddy: IBuddy);
begin
  if FileExists(OfflineFile(ABuddy)) then SafeDelete(OfflineFile(ABuddy));
end;

function OfflineSend(ABuddy: IBuddy): Integer;
var
  A: TJSONArray;
begin
  Result := 0;
  if not ABuddy.MaySendText then exit;
  A := OfflineLoad(ABuddy);
  try
    while (A.Count > 0) and ABuddy.SendIM('[delayed] ' + A.Strings[0]) do begin
      A.Delete(0);
      Inc(Result);
    end; // '[delayed]' is not translated, it would tell them our language
    if Result > 0 then OfflineSave(ABuddy, A);
  finally
    A.Free;
  end;
end;

function LogFileName(ABuddy: IBuddy): String;
begin
  Result := ConcatPaths([ABuddy.Client.Config.DataDir, ABuddy.ID + '.log']);
end;

function LogIsActive(ABuddy: IBuddy): Boolean;
begin
  // no-trace mode never keeps anything on disk, whatever the per-chat setting
  if ABuddy.Client.Config.GetInt('NoTrace', 0) = 1 then exit(False);
  Result := ABuddy.Client.Config.GetInt('Log_' + ABuddy.ID, 0) = 1;
end;

function LogExists(ABuddy: IBuddy): Boolean;
begin
  Result := FileExists(LogFileName(ABuddy));
end;

procedure LogActivate(ABuddy: IBuddy; AActive: Boolean);
begin
  if AActive = LogIsActive(ABuddy) then exit;
  if not AActive then LogWrite(ABuddy, '*** ' + LOG_STOPPED);
  ABuddy.Client.Config.SetInt('Log_' + ABuddy.ID, Ord(AActive));
  ABuddy.Client.Config.Save;
  if AActive then begin
    if not LogExists(ABuddy) then LogWrite(ABuddy, '*** ' + LOG_HEADER);
    LogWrite(ABuddy, '*** ' + LOG_STARTED);
  end;
end;

procedure LogDelete(ABuddy: IBuddy);
begin
  if LogExists(ABuddy) then SafeDelete(LogFileName(ABuddy));
end;

procedure LogWrite(ABuddy: IBuddy; const ALine: String);
var
  F: TFileStream = nil;
  L: String;
begin
  if not LogIsActive(ABuddy) or (ChatTimer(ABuddy) > 0) then exit;
  L := FormatDateTime('yyyy-mm-dd hh:nn:ss ', Now) + ALine + LineEnding;
  try
    if LogExists(ABuddy) then begin
      F := TFileStream.Create(LogFileName(ABuddy), fmOpenReadWrite or fmShareDenyWrite);
      F.Seek(0, soEnd);
    end
    else
      F := TFileStream.Create(LogFileName(ABuddy), fmCreate);
    F.WriteBuffer(L[1], Length(L));
  except
    on E: Exception do WriteLn('E ', E.Message);
  end;
  F.Free;
end;

function ChatTimer(ABuddy: IBuddy): Integer;
begin
  Result := ABuddy.Client.Config.GetInt('Timer_' + ABuddy.ID, 0);
end;

procedure SaveInt(ABuddy: IBuddy; const AKey: String; AValue: Integer);
begin
  if ABuddy.Client.Config.GetInt(AKey + ABuddy.ID, 0) = AValue then exit;
  ABuddy.Client.Config.SetInt(AKey + ABuddy.ID, AValue);
  ABuddy.Client.Config.Save;
end;

procedure SetChatTimer(ABuddy: IBuddy; ASeconds: Integer);
begin
  SaveInt(ABuddy, 'Timer_', ASeconds);
end;

function DestroyPending(ABuddy: IBuddy): Boolean;
begin
  Result := ABuddy.Client.Config.GetInt('DestroyPending_' + ABuddy.ID, 0) = 1;
end;

procedure SetDestroyPending(ABuddy: IBuddy; AValue: Boolean);
begin
  SaveInt(ABuddy, 'DestroyPending_', Ord(AValue));
end;

function TimerPending(ABuddy: IBuddy): Boolean;
begin
  Result := ABuddy.Client.Config.GetInt('TimerPending_' + ABuddy.ID, 0) = 1;
end;

procedure SetTimerPending(ABuddy: IBuddy; AValue: Boolean);
begin
  SaveInt(ABuddy, 'TimerPending_', Ord(AValue));
end;

procedure DestroyFiles(ABuddy: IBuddy);
begin
  OfflineClear(ABuddy);
  LogDelete(ABuddy);
end;

procedure ForgetBuddy(ABuddy: IBuddy);
begin
  DestroyFiles(ABuddy);
  SetChatTimer(ABuddy, 0);
  SetDestroyPending(ABuddy, False);
  SetTimerPending(ABuddy, False);
  if LogIsActive(ABuddy) then begin
    ABuddy.Client.Config.SetInt('Log_' + ABuddy.ID, 0);
    ABuddy.Client.Config.Save;
  end;
end;

end.
