{ TorChat - Protocol message 'message_seen' (read receipt)

  Tells the other side that we have read/seen the instant messages it sent us,
  so it can show a discreet "seen" marker next to those messages. It carries no
  payload. Cooperating clients only; a plain TorChat client simply ignores an
  unknown command, so this stays compatible.

  License: GPL version 3 or later }
unit tc_prot_message_seen;

{$mode objfpc}{$H+}

interface

uses
  tc_interface,
  tc_protocol;

type
  { TMsgMessageSeen

      message_seen

    Sent to confirm that we have read the messages the buddy sent us. }
  TMsgMessageSeen = class(TMsg)
  strict protected
    procedure Serialize; override;
    procedure ExecuteWithBuddy; override;
  public
    constructor Create(ABuddy: IBuddy); reintroduce;
    class function GetCommand: String; override;
    procedure Parse; override;
  end;

implementation

{ TMsgMessageSeen }

class function TMsgMessageSeen.GetCommand: String;
begin
  Result := 'message_seen';
end;

constructor TMsgMessageSeen.Create(ABuddy: IBuddy);
begin
  inherited Create(ABuddy);
end;

procedure TMsgMessageSeen.Serialize;
begin
  FBinaryContent := '';
end;

procedure TMsgMessageSeen.Parse;
begin
  // no content
end;

procedure TMsgMessageSeen.ExecuteWithBuddy;
begin
  // only buddies on our roster can talk to us
  if FBuddy in FClient.Roster then
    FClient.OnMessageSeen(FBuddy);
end;

begin
  RegisterMessageClass(TMsgMessageSeen);
end.
