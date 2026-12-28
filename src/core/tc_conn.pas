{ TorChat - THiddenConnection, implementation of a connection between buddies

  Copyright (C) 2012 Bernd Kreuss <prof7bit@gmail.com>

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.

  This code is distributed in the hope that it will be useful, but WITHOUT ANY
  WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
  FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
  details.
}
unit tc_conn;

{$mode objfpc}{$H+}

interface

uses
  Classes,
  SysUtils,
  tc_net,
  tc_interface,
  tc_protocol;

type

  { THiddenConnection is reference counted, use it only with variables of
    type IHiddenConnection. The only way to get rid of it is Disconnect(),
    this triggers the same events that also happen when the TCP connection
    fails and removes all references to it in other objects. }
  THiddenConnection = class(TInterfacedObject, IHiddenConnection)
  strict private
    FPingBuddyID: String;
    FPingCookie: String;
    FKnownBuddyID: String; // used for debug output
    FTimeCreated: TDateTime;
    FSocket: TNetSocket;
    FClient: IClient;
    FBuddy: IBuddy;
    FIsOutgoing: Boolean;
    procedure OnSocketClosed(ASocket: TNetSocket; const Error: String);
    procedure OnTCPFail(ASocket: TNetSocket; const Error: String);
    procedure OnReceive(ASocket: TNetSocket);
    procedure OnReceivedLine(EncodedLine: String);
  public
    constructor Create(AClient: IClient; ASocket: TNetSocket; ABuddy: IBuddy);
    destructor Destroy; override;
    procedure Disconnect;
    procedure Send(AData: String);
    procedure SendLine(AEncodedLine: String);
    procedure SetPingData(AID: String; ACookie: String);
    procedure SetBuddy(ABuddy: IBuddy);
    function IsOutgoing: Boolean;
    function IsOpen: Boolean;
    function PendingBytes: Integer;
    function DebugInfo: String;
    function Buddy: IBuddy;
    function Client: IClient;
    function TimeCreated: TDateTime;
    function PingBuddyID: String;
    function PingCookie: String;
  end;

implementation
uses
  tc_const,
  tc_misc;

{ THiddenConnection }

constructor THiddenConnection.Create(AClient: IClient; ASocket: TNetSocket; ABuddy: IBuddy);
begin
  FTimeCreated := Now;
  FSocket := ASocket;
  FSocket.OnConnect := nil;
  FSocket.OnData := @OnReceive;
  FSocket.OnClose := @OnSocketClosed;
  FClient := AClient;
  FBuddy := ABuddy;
  FIsOutgoing := Assigned(ABuddy);
  if IsOutgoing then
    WriteLn('<==== connected to', DebugInfo)
  else
    WriteLn('====> connected from', DebugInfo);
end;

destructor THiddenConnection.Destroy;
begin
  if Assigned(FSocket) then FSocket.Close;
  if FPingCookie <> '' then
    Client.CookieList.Remove(FPingCookie);
  inherited Destroy;
end;

procedure THiddenConnection.OnSocketClosed(ASocket: TNetSocket; const Error: String);
var
  Keep: IHiddenConnection;
begin
  Keep := Self;
  // process what was received before the other side hung up
  FClient.Queue.PumpAll;
  OnTCPFail(ASocket, Error);
end;

procedure THiddenConnection.OnTCPFail(ASocket: TNetSocket; const Error: String);
var
  Keep: IHiddenConnection;
  B: IBuddy;
begin
  if not Assigned(FSocket) then exit;
  Keep := Self; // don't let the refcount reach zero before we are done
  WriteLn('<=/=> disconnect ' + DebugInfo + ' ' + Error);
  FSocket.Close;
  FSocket := nil;

  // remove references to the connection in all other objects.
  B := FBuddy;
  FBuddy := nil;
  if Assigned(B) then begin
    // the buddy might meanwhile be using a newer connection
    if IsOutgoing then begin
      if B.ConnOutgoing = Keep then B.SetOutgoing(nil);
    end
    else
      if B.ConnIncoming = Keep then B.SetIncoming(nil);
  end;
  FClient.UnregisterAnonConnection(Keep);
end;

procedure THiddenConnection.Disconnect;
begin
  OnTCPFail(FSocket, 'forced');
end;

procedure THiddenConnection.OnReceive(ASocket: TNetSocket);
var
  Keep: IHiddenConnection;
  Buf: RawByteString;
  Line: String;
  Start, P, L: Integer;
begin
  Keep := Self;
  Buf := ASocket.InBuf;
  ASocket.InBuf := '';
  L := Length(Buf);
  Start := 1;
  repeat
    P := IndexByte(Buf[Start], L - Start + 1, 10);
    if P < 0 then break;
    if P > 0 then begin
      Line := Copy(Buf, Start, P);
      OnReceivedLine(Line);
    end;
    Inc(Start, P + 1);
  until (Start > L) or not Assigned(FSocket);
  if not Assigned(FSocket) then exit;
  Buf := Copy(Buf, Start, L);
  if Length(Buf) > MAX_LINE_LENGTH then
    OnTCPFail(ASocket, 'line too long')
  else
    ASocket.InBuf := Buf;
end;

procedure THiddenConnection.OnReceivedLine(EncodedLine: String);
var
  Command: String;
  MsgClass: TMsgClass;
  Msg: IProtocolMessage;
begin
  if Pos(' ', EncodedLine) > 0 then
    Command := PopFirstWord(EncodedLine)
  else begin
    // this is a command without arguments.
    Command := Trim(EncodedLine);
    EncodedLine := '';
  end;

  MsgClass := GetMsgClassFromCommand(Command);
  if IsOutgoing = MsgClass.ReceiveOnOutgoing then begin
    Msg := MsgClass.Create(Self, Command, EncodedLine);
    try
      Msg.Parse;
      Client.Queue.Put(Msg);
    except
      on Ex: Exception do
        WriteLnF('E error while parsing protocol command ''%s'': %s',
          [Command, Ex.Message]);
    end;
  end
  else
    WriteLnF('W received %s on wrong connection %s, ignoring.',
      [Command, DebugInfo]);
end;

procedure THiddenConnection.Send(AData: String);
begin
  if Assigned(FSocket) then FSocket.Send(AData);
end;

procedure THiddenConnection.SendLine(AEncodedLine: String);
begin
  Send(AEncodedLine + #10);
end;

procedure THiddenConnection.SetPingData(AID: String; ACookie: String);
begin
  FPingBuddyID := AID;
  FPingCookie := ACookie;
end;

procedure THiddenConnection.SetBuddy(ABuddy: IBuddy);
begin
  FBuddy := ABuddy;
  FKnownBuddyID := ABuddy.ID;
end;

function THiddenConnection.IsOutgoing: Boolean;
begin
  Result := FIsOutgoing;
end;

function THiddenConnection.IsOpen: Boolean;
begin
  Result := Assigned(FSocket);
end;

function THiddenConnection.PendingBytes: Integer;
begin
  if Assigned(FSocket) then Result := FSocket.Pending else Result := 0;
end;

function THiddenConnection.DebugInfo: String;
var
  ID : String;
begin
  if Assigned(FBuddy) then
    ID := FBuddy.ID
  else if FKnownBuddyID <> '' then
    ID := FKnownBuddyID
  else if FPingBuddyID <> '' then
    ID := 'allegedly from ' + FPingBuddyID
  else
    ID := 'unknown';
  Result := ' (' + ID;
  if IsOutgoing then
    Result := Result + ' outgoing)'
  else
    Result := Result + ' incoming)';
end;

function THiddenConnection.Buddy: IBuddy;
begin
  Result := FBuddy;
end;

function THiddenConnection.Client: IClient;
begin
  Result := FClient;
end;

function THiddenConnection.TimeCreated: TDateTime;
begin
  Result := FTimeCreated;
end;

function THiddenConnection.PingBuddyID: String;
begin
  Result := FPingBuddyID;
end;

function THiddenConnection.PingCookie: String;
begin
  Result := FPingCookie;
end;

end.
