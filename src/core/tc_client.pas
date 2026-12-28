{ TorChat - TTorChatClient, this component is implememting the client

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

unit tc_client;

{$mode objfpc}{$H+}
{$modeswitch nestedprocvars}

interface

uses
  Classes,
  SysUtils,
  tc_interface,
  tc_msgqueue,
  tc_net,
  tc_tor,
  tc_cookie_list;

type
  { TTorChatClient implements the interface IClient.
    Together with all its contained objects this represents
    a fully functional TorChat client. The GUI (or
    libpurpletorchat or a command line client) will
    derive a class from TTorChatClient overriding the
    virtual event methods (the methods that start with On
    (see the definition of IClient) to hook into the
    events and then create an instance of it.
    The GUI also must call TorChatClient.Pump() in regular
    intervals (1 second or so) from within the GUI-thread.
    Aditionally whenever there is an incoming chat message,
    status change or other event then TorChatClient will
    fire the OnNotifyGui event and as a response the
    GUI should schedule an additional call to Pump()
    from the GUI thread immediately. All other event method
    calls will then always originate from the thread that
    is calling Pump(), this method will process one queued
    event per call, it will never block and if there are
    no events and nothing else to do it will just return.}
  TTorChatClient = class(TComponent, IClient)
  strict private
    FMainThread: TThreadID;
    FPumping: Boolean;
    FProfileName: String;
    FClientConfig: IClientConfig;
    FRoster: IRoster;
    FTempList: ITempList;
    FIsDestroying: Boolean;
    FListenPort: DWord;
    FTorHost: String;
    FTorPort: DWord;
    FTor: TTor;
    FQueue: IMsgQueue;
    FHSNameOK: Boolean;
    FStatus: TTorchatStatus;
    FConnInList: IInterfaceList;
    FCookieList: ICookieList;
    FFileTransfers: IInterfaceList;
    FNet: TNetPoller;
    FListener: TNetSocket;
    procedure OnListenerAccept(ASocket: TNetSocket);
    procedure CheckHiddenServiceName;
    procedure CheckAnonConnTimeouts;
    procedure CheckFileTransfers;
  public
    constructor Create(AOwner: TComponent; AProfileName: String); reintroduce;
    destructor Destroy; override;
    procedure Pump;
    procedure OnNeedPump; virtual; abstract;
    procedure OnGotOwnID; virtual; abstract;
    procedure OnBuddyStatusChange(ABuddy: IBuddy); virtual; abstract;
    procedure OnBuddyAvatarChange(ABuddy: IBuddy); virtual; abstract;
    procedure OnBuddyAliasChange(ABuddy: IBuddy); virtual; abstract;
    procedure OnBuddyAdded(ABuddy: IBuddy); virtual; abstract;
    procedure OnBuddyRemoved(ABuddy: IBuddy); virtual; abstract;
    procedure OnInstantMessage(ABuddy: IBuddy; AText: String); virtual; abstract;
    procedure OnMessageSeen(ABuddy: IBuddy); virtual; abstract;
    procedure OnIncomingFileTransfer(ABuddy: IBuddy; AID: String; AFileName: String; AFileSize: UInt64; ABlockSize: Integer); virtual; abstract;
    function OnDestroyChat(ABuddy: IBuddy): Boolean; virtual; abstract;
    function OnChatTimer(ABuddy: IBuddy; ASeconds: Integer): Boolean; virtual; abstract;
    procedure OnDestroyReply(ABuddy: IBuddy; ACommand: String; AResult: TDestroyResult); virtual; abstract;
    function UserAddBuddy(AID, AAlias: String): IBuddy;
    function MainThread: TThreadID;
    procedure AddFileTransfer(ATransfer: IFileTransfer);
    procedure RemoveFileTransfer(ATransfer: IFileTransfer);
    function FindFileTransferSend(Id: String): IFileTransfer;
    function FindFileTransferRecv(Id: String): IFileTransfer;
    function FindFileTransfer(GuiID: Pointer): IFileTransfer;
    function Roster: IRoster;
    function TempList: ITempList;
    function Queue: IMsgQueue;
    function CookieList: ICookieList;
    function Config: IClientConfig;
    function IsDestroying: Boolean;
    function ProfileName: String;
    function TorHost: String;
    function TorPort: DWord;
    function HSNameOK: Boolean;
    function Status: TTorchatStatus;
    function Net: TNetPoller;
    function TorReady: Boolean;
    function TorProgress: Integer;
    function TorProblem: String;
    function ListenOK: Boolean;
    function ListenPort: DWord;
    procedure SetStatus(AStatus: TTorchatStatus);
    procedure SetOwnAvatarData(RGB, Alpha: String);
    procedure SetOwnProfile(AName, AText: String);
    procedure RegisterAnonConnection(AConn: IHiddenConnection);
    procedure UnregisterAnonConnection(AConn: IHiddenConnection);
  end;


implementation
uses
  tc_templist,
  tc_roster,
  tc_buddy,
  tc_config,
  tc_misc,
  tc_conn,
  tc_const;

{ TTorChatClient }

constructor TTorChatClient.Create(AOwner: TComponent; AProfileName: String);
begin
  FIsDestroying := False;
  Inherited Create(AOwner);
  FNet := TNetPoller.Create;
  FStatus := TORCHAT_OFFLINE;
  FMainThread := ThreadID;
  FProfileName := AProfileName;
  FClientConfig := TClientConfig.Create(AProfileName);
  Randomize;
  FHSNameOK := False;
  FConnInList := TInterfaceList.Create;
  FFileTransfers := TInterfaceList.Create;
  FQueue := TMsgQueue.Create(Self);
  FTempList := TTempList.Create(Self);
  FRoster := TRoster.Create(Self);
  FCookieList := TCookieList.Create;
  FRoster.Load;

  FListenPort := Config.ListenPort;
  FListener := Net.Listen(Config.ListenInterface, FListenPort);
  // with our own Tor we can use any other port if this one is occupied
  if not Config.UseExternalTor then
    while not Assigned(FListener) and (FListenPort > 1024) do begin
      Dec(FListenPort);
      FListener := Net.Listen(Config.ListenInterface, FListenPort);
    end;
  if Assigned(FListener) then
    FListener.OnAccept := @OnListenerAccept
  else
    WriteLnF('E could not bind %s:%d for listening, this will not work!',
      [Config.ListenInterface, FListenPort]);
  AddPortToList(FListenPort);

  FTor := TTor.Create(Self, Self, FListenPort);
  FTorHost := FTor.TorHost;
  FTorPort := FTor.TorPort;
end;

destructor TTorChatClient.Destroy;
var
  Conn: IHiddenConnection;
begin
  WriteLn('start destroying TorChatClient');
  FIsDestroying := True;
  FFileTransfers.Clear;

  // disconnect all buddies
  Roster.DoDisconnectAll;
  TempList.DoDisconnectAll;

  // disconnect all remaining incoming connections
  while FConnInList.Count > 0 do begin
    Conn := IHiddenConnection(FConnInList.Items[0]);
    Conn.Disconnect; // this will remove it from FConnInList
    Conn := nil;     // remove last reference, free it now.
  end;

  FQueue.Clear;
  FRoster.Clear;
  FTempList.Clear;
  RemovePortFromList(FListenPort);
  // Tor needs a moment to tell the others that the connections were closed.
  // Without this they would see us online until their timeout of 4 minutes.
  if TorReady then Sleep(400);
  FreeAndNil(FTor);
  FreeAndNil(FNet);
  inherited Destroy;
end;

procedure TTorChatClient.Pump;
var
  WasReady: Boolean;
  Buddy: IBuddy;
begin
  if FIsDestroying or FPumping then exit;
  FPumping := True;
  try
    WasReady := TorReady;
    FTor.CheckState;
    if TorReady and not WasReady then
      for Buddy in Roster do
        Buddy.ReconnectSoon;
    CheckHiddenServiceName;
    FNet.Poll;
    Queue.PumpAll;
    Roster.CheckState;
    TempList.CheckState;
    CheckAnonConnTimeouts;
    CheckFileTransfers;
  finally
    FPumping := False;
  end;
end;

function TTorChatClient.UserAddBuddy(AID, AAlias: String): IBuddy;
var
  Buddy: IBuddy;
begin
  // first try the templist
  Buddy := TempList.ByID(AID);
  if Assigned(Buddy) then begin
    Buddy.SetLocalAlias(AAlias);
    Roster.AddBuddyNoCallback(Buddy);
    TempList.RemoveBuddy(Buddy);
    Buddy.ResetAllTimes;
    Buddy.SendAddMe;
    Result := Buddy;
  end

  // otherwise try to create a new one
  else begin
    Buddy := TBuddy.Create(Self);
    if Buddy.InitID(AID) then begin
      Buddy.SetLocalAlias(AAlias);
      Roster.AddBuddyNoCallback(Buddy);
      Result := Buddy;
    end
    else begin
      Result := nil;
    end;
  end;
end;

function TTorChatClient.MainThread: TThreadID;
begin
  Result := FMainThread;
end;

procedure TTorChatClient.AddFileTransfer(ATransfer: IFileTransfer);
begin
  FFileTransfers.Add(ATransfer);
end;

procedure TTorChatClient.RemoveFileTransfer(ATransfer: IFileTransfer);
begin
  FFileTransfers.Remove(ATransfer);
end;

function TTorChatClient.FindFileTransferSend(Id: String): IFileTransfer;
var
  I: Integer;
  FT: IFileTransfer;
begin
  Result := nil;
  for I := FFileTransfers.Count - 1 downto 0 do begin
    FT := IFileTransfer(FFileTransfers.Items[I]);
    if FT.IsSender and (FT.ID = ID) then
      exit(FT);
  end;
end;

function TTorChatClient.FindFileTransferRecv(Id: String): IFileTransfer;
var
  I: Integer;
  FT: IFileTransfer;
begin
  Result := nil;
  for I := FFileTransfers.Count - 1 downto 0 do begin
    FT := IFileTransfer(FFileTransfers.Items[I]);
    if (not FT.IsSender) and (FT.ID = ID) then
      exit(FT);
  end;
end;

function TTorChatClient.FindFileTransfer(GuiID: Pointer): IFileTransfer;
var
  I: Integer;
  F: IFileTransfer;
begin
  Result := nil;
  for I := FFileTransfers.Count - 1 downto 0 do begin
    F := IFileTransfer(FFileTransfers.Items[I]);
    if F.GuiID = GuiID then
      exit(F);
  end;
end;

function TTorChatClient.Roster: IRoster;
begin
  Result := FRoster;
end;

function TTorChatClient.TempList: ITempList;
begin
  Result := FTempList;
end;

function TTorChatClient.Queue: IMsgQueue;
begin
  Result := FQueue;
end;

function TTorChatClient.CookieList: ICookieList;
begin
  Result := FCookieList;
end;

function TTorChatClient.Config: IClientConfig;
begin
  Result := FClientConfig;
end;

function TTorChatClient.IsDestroying: Boolean;
begin
  Result := FIsDestroying;
end;

function TTorChatClient.ProfileName: String;
begin
  Result := FProfileName;
end;

function TTorChatClient.TorHost: String;
begin
  Result := FTorHost;
end;

function TTorChatClient.TorPort: DWord;
begin
  Result := FTorPort;
end;

function TTorChatClient.HSNameOK: Boolean;
begin
  Result := FHSNameOK;
end;

function TTorChatClient.Status: TTorchatStatus;
begin
  Result := FStatus;
end;

function TTorChatClient.Net: TNetPoller;
begin
  Result := FNet;
end;

function TTorChatClient.TorReady: Boolean;
begin
  Result := Assigned(FTor) and FTor.Ready;
end;

function TTorChatClient.TorProgress: Integer;
begin
  Result := FTor.Progress;
end;

function TTorChatClient.TorProblem: String;
begin
  Result := FTor.Problem;
end;

function TTorChatClient.ListenOK: Boolean;
begin
  Result := Assigned(FListener);
end;

function TTorChatClient.ListenPort: DWord;
begin
  Result := FListenPort;
end;

procedure TTorChatClient.SetStatus(AStatus: TTorchatStatus);
var
  Buddy: IBuddy;
begin
  writeln('TTorChatClient.SetStatus(', AStatus, ')');
  if (AStatus = TORCHAT_OFFLINE) and (FStatus <> TORCHAT_OFFLINE) then begin
    FStatus := AStatus;
    Roster.DoDisconnectAll;
    TempList.DoDisconnectAll;
    exit;
  end;
  if (AStatus <> TORCHAT_OFFLINE) and (FStatus = TORCHAT_OFFLINE) then
    for Buddy in Roster do
      Buddy.ReconnectSoon;
  FStatus := AStatus;
  for Buddy in Roster do
    if Buddy.IsFullyConnected then
      Buddy.SendStatus;
end;

procedure TTorChatClient.SetOwnAvatarData(RGB, Alpha: String);
var
  Buddy: IBuddy;
begin
  Config.SetString('Avatar', RGB, True);
  Config.SetString('AvatarAlpha', Alpha, True);
  Config.Save;
  for Buddy in Roster do
    Buddy.SendAvatar;
  for Buddy in TempList do
    Buddy.SendAvatar;
end;

procedure TTorChatClient.SetOwnProfile(AName, AText: String);
var
  Buddy: IBuddy;
begin
  Config.SetString('ProfileName', LineBreaksAnyToSpace(AName));
  Config.SetString('ProfileText', LineBreaksAnyToNative(AText));
  Config.Save;
  for Buddy in Roster do
    Buddy.SendProfile;
  for Buddy in TempList do
    Buddy.SendProfile;
end;

procedure TTorChatClient.RegisterAnonConnection(AConn: IHiddenConnection);
begin
  FConnInList.Add(AConn);
  WriteLnF(
    'TTorChatClient.RegisterConnection() have now %d anonymous connections',
    [FConnInList.Count]);
end;

procedure TTorChatClient.UnregisterAnonConnection(AConn: IHiddenConnection);
begin
  // only incoming connections are in this list
  if FConnInList.IndexOf(AConn) <> -1 then begin
    FConnInList.Remove(AConn);
    WriteLnF(
      'TTorChatClient.UnregisterConnection() removed %s, %d anonymous connections left',
      [AConn.DebugInfo, FConnInList.Count]);
  end;
end;

procedure TTorChatClient.OnListenerAccept(ASocket: TNetSocket);
var
  C : IHiddenConnection;
begin
  writeln('TTorChatClient.OnListenerAccept()');
  if FIsDestroying or (FStatus = TORCHAT_OFFLINE)
  or (FConnInList.Count >= MAX_ANON_CONNECTIONS) then
    ASocket.Close
  else begin
    C := THiddenConnection.Create(Self, ASocket, nil);
    RegisterAnonConnection(C);
  end;
end;

procedure TTorChatClient.CheckHiddenServiceName;
var
  HSName: String;
begin
  if not FHSNameOK then begin;
      HSName := FTor.HiddenServiceName;
      if HSName <> '' then begin
        writelnF('I profile "%s": HiddenService name is %s',
          [ProfileName, HSName]);
        Roster.SetOwnID(HSName);
        FHSNameOK := True;
        OnGotOwnID;
      end;
  end;
end;

procedure TTorChatClient.CheckAnonConnTimeouts;
var
  Buddy: IBuddy;
  Conn: IHiddenConnection;
  I: Integer;
begin
  for I := FConnInList.Count - 1 downto 0 do begin
    Conn := IHiddenConnection(FConnInList.Items[I]);
    if TimeSince(Conn.TimeCreated) > SECONDS_WAIT_FOR_PONG then begin
      if Conn.PingBuddyID <> '' then begin
        Buddy := Roster.ByID(Conn.PingBuddyID);
        if not Assigned(Buddy) then
          Buddy := TempList.ByID(Conn.PingBuddyID);
        if Assigned(Buddy) then
          Buddy.ForgetLastPing;
        WriteLnF('anonymous connection (allegedly %s) timed out, closing',
          [Conn.PingBuddyID]);
      end
      else
        WriteLn('anonymous connection timed out, closing');
      Conn.Disconnect;
    end;
  end;
end;

procedure TTorChatClient.CheckFileTransfers;
var
  FT: IFileTransfer;
  I, N: Integer;
begin
  for I := FFileTransfers.Count -1 downto 0 do begin
    FT :=  IFileTransfer(FFileTransfers.Items[I]);
    for N := 1 to FILE_TRANSFER_BLOCKS_WAIT do
      FT.CheckState;
  end;
end;

end.

