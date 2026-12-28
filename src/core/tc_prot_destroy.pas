{ TorChat - Protocol messages 'destroy_chat', 'chat_timer' and 'destroy_reply'
  (self-destructing conversations, since version 3.1)

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.

  This code is distributed in the hope that it will be useful, but WITHOUT ANY
  WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
  FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
  details.
}
unit tc_prot_destroy;

{$mode objfpc}{$H+}

interface

uses
  tc_interface,
  tc_protocol;

const
  CMD_DESTROY_CHAT = 'destroy_chat';
  CMD_CHAT_TIMER = 'chat_timer';
  MAX_CHAT_TIMER = 7 * 24 * 3600;

type
  { TMsgDestroyChat

      destroy_chat

    Asks the other side to delete the whole conversation with us. This is a
    request to a cooperating client and not a guarantee, they might have made
    a copy or use a modified client. The answer is destroy_reply. }
  TMsgDestroyChat = class(TMsg)
  strict protected
    procedure Serialize; override;
    procedure ExecuteWithBuddy; override;
  public
    constructor Create(ABuddy: IBuddy); reintroduce;
    class function GetCommand: String; override;
    procedure Parse; override;
  end;

  { TMsgChatTimer

      chat_timer <seconds>

    From now on the messages of this conversation shall disappear on both
    sides after this time, 0 means switched off. Answer is destroy_reply. }
  TMsgChatTimer = class(TMsg)
  strict protected
    FSeconds: Integer;
    procedure Serialize; override;
    procedure ExecuteWithBuddy; override;
  public
    constructor Create(ABuddy: IBuddy; ASeconds: Integer); reintroduce;
    class function GetCommand: String; override;
    procedure Parse; override;
  end;

  { TMsgDestroyReply

      destroy_reply <command> <ok|refused>

    Older clients are sending not_implemented instead. }
  TMsgDestroyReply = class(TMsg)
  strict protected
    FRequest: String;
    FAccepted: Boolean;
    procedure Serialize; override;
    procedure ExecuteWithBuddy; override;
  public
    constructor Create(ABuddy: IBuddy; ARequest: String; AAccepted: Boolean); reintroduce;
    class function GetCommand: String; override;
    procedure Parse; override;
  end;

implementation

uses
  sysutils;

{ TMsgDestroyChat }

class function TMsgDestroyChat.GetCommand: String;
begin
  Result := CMD_DESTROY_CHAT;
end;

constructor TMsgDestroyChat.Create(ABuddy: IBuddy);
begin
  inherited Create(ABuddy);
end;

procedure TMsgDestroyChat.Serialize;
begin
  FBinaryContent := '';
end;

procedure TMsgDestroyChat.Parse;
begin
  // no content
end;

procedure TMsgDestroyChat.ExecuteWithBuddy;
var
  Msg: IProtocolMessage;
begin
  if not (FBuddy in FClient.Roster) then exit;
  Msg := TMsgDestroyReply.Create(FBuddy, CMD_DESTROY_CHAT, FClient.OnDestroyChat(FBuddy));
  Msg.Send;
end;

{ TMsgChatTimer }

class function TMsgChatTimer.GetCommand: String;
begin
  Result := CMD_CHAT_TIMER;
end;

constructor TMsgChatTimer.Create(ABuddy: IBuddy; ASeconds: Integer);
begin
  inherited Create(ABuddy);
  FSeconds := ASeconds;
end;

procedure TMsgChatTimer.Serialize;
begin
  FBinaryContent := IntToStr(FSeconds);
end;

procedure TMsgChatTimer.Parse;
begin
  FSeconds := StrToIntDef(Trim(FBinaryContent), -1);
end;

procedure TMsgChatTimer.ExecuteWithBuddy;
var
  Msg: IProtocolMessage;
begin
  if not (FBuddy in FClient.Roster) then exit;
  if (FSeconds < 0) or (FSeconds > MAX_CHAT_TIMER) then begin
    LogWarningAndIgnore;
    exit;
  end;
  Msg := TMsgDestroyReply.Create(FBuddy, CMD_CHAT_TIMER, FClient.OnChatTimer(FBuddy, FSeconds));
  Msg.Send;
end;

{ TMsgDestroyReply }

class function TMsgDestroyReply.GetCommand: String;
begin
  Result := 'destroy_reply';
end;

constructor TMsgDestroyReply.Create(ABuddy: IBuddy; ARequest: String; AAccepted: Boolean);
begin
  inherited Create(ABuddy);
  FRequest := ARequest;
  FAccepted := AAccepted;
end;

procedure TMsgDestroyReply.Serialize;
begin
  if FAccepted then
    FBinaryContent := FRequest + ' ok'
  else
    FBinaryContent := FRequest + ' refused';
end;

procedure TMsgDestroyReply.Parse;
begin
  FRequest := PopFirstWord(FBinaryContent);
  FAccepted := Trim(FBinaryContent) = 'ok';
end;

procedure TMsgDestroyReply.ExecuteWithBuddy;
begin
  if not (FBuddy in FClient.Roster) then exit;
  if FAccepted then
    FClient.OnDestroyReply(FBuddy, FRequest, drAccepted)
  else
    FClient.OnDestroyReply(FBuddy, FRequest, drRefused);
end;

begin
  RegisterMessageClass(TMsgDestroyChat);
  RegisterMessageClass(TMsgChatTimer);
  RegisterMessageClass(TMsgDestroyReply);
end.
