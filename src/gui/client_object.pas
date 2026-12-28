{ TorChat - connects the core (TTorChatClient) with the GUI.
  License: GPL version 3 or later }
unit client_object;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, tc_client, tc_interface;

type
  { TGuiClient, all events are called from within Pump() }
  TGuiClient = class(TTorChatClient)
  public
    procedure OnBuddyAdded(ABuddy: IBuddy); override;
    procedure OnBuddyRemoved(ABuddy: IBuddy); override;
    procedure OnBuddyStatusChange(ABuddy: IBuddy); override;
    procedure OnBuddyAvatarChange(ABuddy: IBuddy); override;
    procedure OnBuddyAliasChange(ABuddy: IBuddy); override;
    procedure OnInstantMessage(ABuddy: IBuddy; AText: String); override;
    procedure OnMessageSeen(ABuddy: IBuddy); override;
    procedure OnIncomingFileTransfer(ABuddy: IBuddy; AID: String; AFileName: String;
      AFileSize: UInt64; ABlockSize: Integer); override;
    function OnDestroyChat(ABuddy: IBuddy): Boolean; override;
    function OnChatTimer(ABuddy: IBuddy; ASeconds: Integer): Boolean; override;
    procedure OnDestroyReply(ABuddy: IBuddy; ACommand: String; AResult: TDestroyResult); override;
    procedure OnGotOwnID; override;
    procedure OnNeedPump; override;
  end;

function BuddyName(ABuddy: IBuddy): String;

implementation

uses
  main, history, language;

function BuddyName(ABuddy: IBuddy): String;
begin
  Result := ABuddy.LocalAlias;
  if (Result = 'myself') and (ABuddy.ID = ABuddy.Client.Roster.OwnID) then
    exit(MYSELF);
  if Result = '' then Result := ABuddy.ProfileName;
  if Result = '' then Result := ABuddy.ID;
end;

{ TGuiClient }

procedure TGuiClient.OnBuddyAdded(ABuddy: IBuddy);
begin
  if not IsDestroying then FMain.RefreshList;
end;

procedure TGuiClient.OnBuddyRemoved(ABuddy: IBuddy);
begin
  if IsDestroying then exit;
  OfflineClear(ABuddy); // the log belongs to the user, keep it
  FMain.BuddyRemoved(ABuddy);
end;

procedure TGuiClient.OnBuddyStatusChange(ABuddy: IBuddy);
begin
  if not IsDestroying then FMain.BuddyStatusChanged(ABuddy);
end;

procedure TGuiClient.OnBuddyAvatarChange(ABuddy: IBuddy);
begin
  if not IsDestroying then FMain.BuddyChanged(ABuddy);
end;

procedure TGuiClient.OnBuddyAliasChange(ABuddy: IBuddy);
begin
  if not IsDestroying then FMain.BuddyChanged(ABuddy);
end;

procedure TGuiClient.OnInstantMessage(ABuddy: IBuddy; AText: String);
begin
  if not IsDestroying then FMain.MessageReceived(ABuddy, AText);
end;

procedure TGuiClient.OnMessageSeen(ABuddy: IBuddy);
begin
  if not IsDestroying then FMain.MessageSeen(ABuddy);
end;

procedure TGuiClient.OnIncomingFileTransfer(ABuddy: IBuddy; AID: String;
  AFileName: String; AFileSize: UInt64; ABlockSize: Integer);
begin
  if not IsDestroying then
    FMain.FileReceived(ABuddy, AID, AFileName, AFileSize, ABlockSize);
end;

function TGuiClient.OnDestroyChat(ABuddy: IBuddy): Boolean;
begin
  Result := not IsDestroying and FMain.DestroyRequested(ABuddy);
end;

function TGuiClient.OnChatTimer(ABuddy: IBuddy; ASeconds: Integer): Boolean;
begin
  Result := not IsDestroying and FMain.TimerRequested(ABuddy, ASeconds);
end;

procedure TGuiClient.OnDestroyReply(ABuddy: IBuddy; ACommand: String;
  AResult: TDestroyResult);
begin
  if not IsDestroying then FMain.DestroyReply(ABuddy, ACommand, AResult);
end;

procedure TGuiClient.OnGotOwnID;
begin
  FMain.RefreshList;
end;

procedure TGuiClient.OnNeedPump;
begin
  // not needed, the main window is calling Pump() with a timer
end;

end.
