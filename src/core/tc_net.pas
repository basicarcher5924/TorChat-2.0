{ TorChat - minimal non-blocking TCP layer (Windows, winsock2)

  All sockets are polled from the GUI thread by TNetPoller.Poll(), there are
  no network threads and therefore no locking. TorChat only ever listens on
  and connects to the loopback interface, everything else is done by Tor.

  This source is free software; you can redistribute it and/or modify it under
  the terms of the GNU General Public License as published by the Free
  Software Foundation; either version 3 of the License, or (at your option)
  any later version.
}
unit tc_net;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, WinSock2;

type
  TNetSocket = class;
  TNetPoller = class;
  TNetEvent = procedure(ASocket: TNetSocket) of object;
  TNetCloseEvent = procedure(ASocket: TNetSocket; const AReason: String) of object;
  TNetState = (nsConnecting, nsOpen, nsListening, nsClosed);

  { Sockets are owned by the poller. After Close() (or after OnClose has been
    fired) the reference must not be used anymore. }
  TNetSocket = class
  strict private
    FPoller: TNetPoller;
    FHandle: TSocket;
    FState: TNetState;
    FOut: RawByteString;
    procedure Fail(const AReason: String);
    procedure Flush;
    procedure PollConnecting;
    procedure PollRead;
    procedure PollAccept;
  private
    constructor Create(APoller: TNetPoller; AHandle: TSocket; AState: TNetState);
    procedure Poll;
  public
    InBuf: RawByteString;   // received bytes, the consumer removes them
    OnConnect: TNetEvent;
    OnData: TNetEvent;
    OnClose: TNetCloseEvent;
    OnAccept: TNetEvent;    // called with the new socket
    destructor Destroy; override;
    procedure Send(const AData: RawByteString);
    procedure Close;
    function Pending: Integer;
    property State: TNetState read FState;
  end;

  TNetPoller = class
  strict private
    FList: TFPList;
    FPolling: Boolean;
  private
    function Add(AHandle: TSocket; AState: TNetState): TNetSocket;
  public
    constructor Create;
    destructor Destroy; override;
    function Connect(const AHost: String; APort: Word): TNetSocket; // nil on error
    function Listen(const AHost: String; APort: Word): TNetSocket;  // nil on error
    procedure Poll;
    function Count: Integer;
  end;

implementation

const
  READ_CHUNK = 65536;
  MAX_READS_PER_POLL = 8;
  SO_EXCLUSIVEADDRUSE = not 4;

function SetHandleInformation(hObject: THandle; dwMask, dwFlags: DWord): LongBool;
  stdcall; external 'kernel32.dll';

function NewSocket: TSocket;
var
  Mode: u_long;
begin
  Result := WinSock2.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if Result = INVALID_SOCKET then exit;
  Mode := 1;
  ioctlsocket(Result, LongInt(FIONBIO), @Mode);
  SetHandleInformation(THandle(Result), 1, 0); // tor.exe must not inherit it
end;

function MakeAddr(const AHost: String; APort: Word): TSockAddrIn;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.sin_family := AF_INET;
  Result.sin_port := htons(APort);
  Result.sin_addr.S_addr := inet_addr(PAnsiChar(AHost));
end;

{ TNetSocket }

constructor TNetSocket.Create(APoller: TNetPoller; AHandle: TSocket; AState: TNetState);
begin
  FPoller := APoller;
  FHandle := AHandle;
  FState := AState;
end;

destructor TNetSocket.Destroy;
begin
  Close;
  inherited Destroy;
end;

procedure TNetSocket.Close;
begin
  if FState = nsClosed then exit;
  FState := nsClosed;
  OnConnect := nil;
  OnData := nil;
  OnClose := nil;
  OnAccept := nil;
  closesocket(FHandle);
  FHandle := INVALID_SOCKET;
end;

procedure TNetSocket.Fail(const AReason: String);
var
  Callback: TNetCloseEvent;
begin
  if FState = nsClosed then exit;
  Callback := OnClose;
  Close;
  if Assigned(Callback) then Callback(Self, AReason);
end;

procedure TNetSocket.Send(const AData: RawByteString);
begin
  if FState in [nsClosed, nsListening] then exit;
  FOut := FOut + AData;
  if FState = nsOpen then Flush;
end;

function TNetSocket.Pending: Integer;
begin
  Result := Length(FOut);
end;

procedure TNetSocket.Flush;
var
  N: Integer;
begin
  while (FOut <> '') and (FState = nsOpen) do begin
    N := WinSock2.send(FHandle, FOut[1], Length(FOut), 0);
    if N > 0 then
      Delete(FOut, 1, N)
    else
      // hard errors are detected and reported by the next PollRead
      break;
  end;
end;

procedure TNetSocket.PollConnecting;
var
  W, E: TFDSet;
  T: TTimeVal;
begin
  FillChar(W, SizeOf(W), 0);
  FillChar(E, SizeOf(E), 0);
  W.fd_count := 1;
  W.fd_array[0] := FHandle;
  E := W;
  T.tv_sec := 0;
  T.tv_usec := 0;
  if select(0, nil, @W, @E, @T) <= 0 then exit;
  if E.fd_count > 0 then
    Fail('connection refused')
  else if W.fd_count > 0 then begin
    FState := nsOpen;
    if Assigned(OnConnect) then OnConnect(Self);
  end;
end;

procedure TNetSocket.PollRead;
var
  Buf: RawByteString;
  N, I, Err: Integer;
begin
  for I := 1 to MAX_READS_PER_POLL do begin
    if FState <> nsOpen then exit;
    SetLength(Buf, READ_CHUNK);
    N := recv(FHandle, Buf[1], READ_CHUNK, 0);
    if N > 0 then begin
      SetLength(Buf, N);
      InBuf := InBuf + Buf;
      if Assigned(OnData) then OnData(Self);
    end
    else if N = 0 then
      Fail('closed by remote side')
    else begin
      Err := WSAGetLastError;
      if Err <> WSAEWOULDBLOCK then
        Fail('socket error ' + IntToStr(Err));
      exit;
    end;
  end;
end;

procedure TNetSocket.PollAccept;
var
  H: TSocket;
  Mode: u_long;
  S: TNetSocket;
begin
  repeat
    H := WinSock2.accept(FHandle, nil, nil);
    if H = INVALID_SOCKET then exit;
    Mode := 1;
    ioctlsocket(H, LongInt(FIONBIO), @Mode);
    SetHandleInformation(THandle(H), 1, 0);
    S := FPoller.Add(H, nsOpen);
    if Assigned(OnAccept) then OnAccept(S) else S.Close;
  until FState <> nsListening;
end;

procedure TNetSocket.Poll;
begin
  case FState of
    nsConnecting: PollConnecting;
    nsListening: PollAccept;
    nsOpen: begin
      Flush;
      PollRead;
    end;
  end;
end;

{ TNetPoller }

constructor TNetPoller.Create;
begin
  FList := TFPList.Create;
end;

destructor TNetPoller.Destroy;
var
  I: Integer;
begin
  for I := FList.Count - 1 downto 0 do
    TNetSocket(FList[I]).Free;
  FList.Free;
  inherited Destroy;
end;

function TNetPoller.Add(AHandle: TSocket; AState: TNetState): TNetSocket;
begin
  Result := TNetSocket.Create(Self, AHandle, AState);
  FList.Add(Result);
end;

function TNetPoller.Count: Integer;
begin
  Result := FList.Count;
end;

function TNetPoller.Connect(const AHost: String; APort: Word): TNetSocket;
var
  H: TSocket;
  A: TSockAddrIn;
begin
  Result := nil;
  H := NewSocket;
  if H = INVALID_SOCKET then exit;
  A := MakeAddr(AHost, APort);
  if (WinSock2.connect(H, @A, SizeOf(A)) <> 0)
  and (WSAGetLastError <> WSAEWOULDBLOCK) then begin
    closesocket(H);
    exit;
  end;
  Result := Add(H, nsConnecting);
end;

function TNetPoller.Listen(const AHost: String; APort: Word): TNetSocket;
var
  H: TSocket;
  A: TSockAddrIn;
  One: LongInt = 1;
begin
  Result := nil;
  H := NewSocket;
  if H = INVALID_SOCKET then exit;
  // no other local program may hijack our port
  setsockopt(H, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, @One, SizeOf(One));
  A := MakeAddr(AHost, APort);
  if (WinSock2.bind(H, @A, SizeOf(A)) <> 0)
  or (WinSock2.listen(H, 32) <> 0) then begin
    closesocket(H);
    exit;
  end;
  Result := Add(H, nsListening);
end;

procedure TNetPoller.Poll;
var
  I: Integer;
  S: TNetSocket;
begin
  if FPolling then exit;
  FPolling := True;
  try
    for I := FList.Count - 1 downto 0 do begin
      S := TNetSocket(FList[I]);
      if S.State = nsClosed then begin
        FList.Delete(I);
        S.Free;
      end;
    end;
    I := 0;
    while I < FList.Count do begin
      TNetSocket(FList[I]).Poll;
      Inc(I);
    end;
  finally
    FPolling := False;
  end;
end;

var
  WSA: TWSAData;

initialization
  WSAStartup($0202, WSA);

end.
