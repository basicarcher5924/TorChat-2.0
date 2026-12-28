{ TorChat - the messages of one conversation, shown as bubbles.
  Text only: no links, no images and no embedded objects, nothing in a
  received message can ever make the computer connect to somewhere.
  The conversation exists only in the memory of this object.
  License: GPL version 3 or later }
unit chat_view;

{$mode objfpc}{$H+}

interface

uses
  Windows, Classes, SysUtils, Math, Controls, Graphics, Menus, Clipbrd, ui;

type
  TChatItemKind = (ckMe, ckBuddy, ckNotice);

  { TChatView }
  TChatView = class(TUIScrollView)
  strict private
  type
    TItem = record
      Kind: TChatItemKind;
      Name, Text: String;
      Time: TDateTime;
      Life: Integer;
      Expires: TDateTime; // 0: the countdown has not yet started
      Delayed: Boolean;
      Seen: Boolean;      // own message already read by the buddy ("seen")
      Head: Boolean;      // first message of a group (shows name and time)
      DateHead: Boolean;  // first message of a new calendar day (shows a date chip)
      Y, W, H: Integer;   // layout
    end;
  var
    FItems: array of TItem;
    FLayoutWidth, FHeight: Integer;
    FMenu: TPopupMenu;
    FMenuItem: Integer;
    procedure Layout;
    procedure LayoutItem(I: Integer);
    procedure DoCopy(Sender: TObject);
    procedure DoCopyAll(Sender: TObject);
    function ItemAsText(I: Integer): String;
    procedure Wipe(I: Integer);
  protected
    function ContentHeight: Integer; override;
    procedure PaintContent; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Add(AKind: TChatItemKind; const AName, AText: String; ALife: Integer;
      ADelayed: Boolean = False);
    { start the countdown of messages that are now read (or delivered) }
    procedure StartCountdown(AKind: TChatItemKind);
    { mark our own messages as seen by the buddy }
    procedure MarkSeen;
    function RemoveExpired: Boolean;
    procedure Clear; // overwrites the text in memory
    function LastText: String;
  end;

implementation

uses
  language;

const
  WRAP = TEXT_WRAP;
  TEXT_LEFT = 30; // dip; left column of names and message text

{ TChatView }

constructor TChatView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Back := tcWindow;
  FMenu := TPopupMenu.Create(Self);
  FMenuItem := -1;
end;

destructor TChatView.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TChatView.LayoutItem(I: Integer);
var
  Wrap: Integer;
  T: TSize;
begin
  with FItems[I] do begin
    W := 0;
    if Kind = ckNotice then begin
      Canvas.Font.Height := -S(11);
      Wrap := Math.Max(ClientWidth - S(72), S(80));
      T := MeasureText(Canvas, Text, Wrap, WRAP or DT_CENTER);
      H := T.cy + S(10);
    end
    else begin
      Canvas.Font.Height := -S(13);
      Wrap := Math.Max(ClientWidth - S(TEXT_LEFT) - S(16), S(80));
      T := MeasureText(Canvas, Text, Wrap, WRAP);
      if Head then
        H := S(3) + S(17) + T.cy + S(6)
      else
        H := T.cy + S(4);
    end;
  end;
end;

procedure TChatView.Layout;
var
  I, Y: Integer;
  Gap: Integer;
  Head: Boolean;
begin
  if not HandleAllocated then exit;
  Canvas.Font := Font;
  Canvas.Font.Style := [];
  if FLayoutWidth <> ClientWidth then begin
    for I := 0 to High(FItems) do FItems[I].H := 0;
    FLayoutWidth := ClientWidth;
  end;
  Y := S(10);
  for I := 0 to High(FItems) do begin
    Head := (I = 0) or (FItems[I].Kind = ckNotice) or (FItems[I - 1].Kind <> FItems[I].Kind)
      or (FItems[I - 1].Kind = ckNotice) or (FItems[I].Name <> FItems[I - 1].Name)
      or (FItems[I].Time - FItems[I - 1].Time > 5 / (24 * 60));
    if FItems[I].Head <> Head then begin
      FItems[I].Head := Head;
      FItems[I].H := 0;
    end;
    // a date chip (Today / Yesterday / dd/mm/yyyy) starts each new calendar day
    FItems[I].DateHead := (I = 0) or (Trunc(FItems[I].Time) <> Trunc(FItems[I - 1].Time));
    if FItems[I].H = 0 then LayoutItem(I);
    Gap := S(2);
    if (I > 0) and FItems[I].Head then Gap := S(9);
    Inc(Y, Gap);
    if FItems[I].DateHead then Inc(Y, S(30));
    FItems[I].Y := Y;
    Inc(Y, FItems[I].H);
  end;
  FHeight := Y + S(6);
end;

function TChatView.ContentHeight: Integer;
begin
  Result := FHeight;
end;

procedure TChatView.Resize;
var
  AtEnd: Boolean;
begin
  AtEnd := FTop >= MaxTop - S(4);
  inherited Resize;
  Layout;
  if AtEnd then ScrollTo(MaxInt) else ScrollTo(FTop);
end;

function DayLabel(ATime: TDateTime): String;
var
  D: Integer;
begin
  D := Trunc(ATime);
  if D = Trunc(Now) then Result := DATE_TODAY
  else if D = Trunc(Now) - 1 then Result := DATE_YESTERDAY
  else Result := FormatDateTime('dd/mm/yyyy', ATime);
end;

procedure TChatView.PaintContent;
var
  I, Yr, TimeW: Integer;
  PillW, PillX, PillY: Integer;
  R: TRect;
  Rule, NameCol: TColor;
  T, DL: String;
begin
  if FLayoutWidth <> ClientWidth then Layout;
  for I := 0 to High(FItems) do with FItems[I] do begin
    if Y + H < FTop then continue;
    if Y > FTop + ClientHeight then break;
    Yr := Y - FTop;

    // WhatsApp-style centered date chip above the first message of each day
    if DateHead then begin
      Canvas.Font.Height := -S(10);
      Canvas.Font.Style := [];
      DL := DayLabel(Time);
      PillW := MeasureText(Canvas, DL, 2000, DT_SINGLELINE).cx + S(22);
      PillX := (ClientWidth - PillW) div 2;
      PillY := Yr - S(26);
      FillRound(Canvas, Rect(PillX, PillY, PillX + PillW, PillY + S(17)), S(8), TC(tcSidebar));
      Canvas.Font.Color := TC(tcMuted);
      DrawText(Canvas, Rect(PillX, PillY, PillX + PillW, PillY + S(17)), DL,
        DT_CENTER or DT_SINGLELINE or DT_NOPREFIX or DT_VCENTER);
    end;

    if Kind = ckNotice then begin
      Canvas.Font.Height := -S(11);
      Canvas.Font.Style := [];
      Canvas.Font.Color := TC(tcMuted);
      DrawText(Canvas, Rect(S(36), Yr + S(5), ClientWidth - S(36), Yr + H),
        Text, WRAP or DT_CENTER);
      continue;
    end;

    // a thin vertical rule marks who wrote it: accent for me, grey for the buddy
    if Kind = ckMe then begin
      Rule := TC(tcAccent);
      NameCol := TC(tcAccent);
    end
    else begin
      Rule := TC(tcBorder);
      NameCol := TC(tcText);
    end;
    FillRound(Canvas, Rect(S(16), Yr + S(2), S(16) + S(3), Yr + H - S(1)), S(1), Rule);

    if Head then begin
      Canvas.Font.Height := -S(11);
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := NameCol;
      DrawText(Canvas, Rect(S(TEXT_LEFT), Yr + S(3), ClientWidth - S(150), Yr + S(19)),
        Name, TEXT_LINE);
      Canvas.Font.Height := -S(10);
      Canvas.Font.Style := [];
      Canvas.Font.Color := TC(tcMuted);
      T := FormatDateTime('hh:nn', Time);
      // discreet delivery status for our own messages, like a messaging app
      if Kind = ckMe then begin
        if Delayed then
          T := NOTICE_DELAYED + '  ' + T   // pendiente
        else if Seen then
          T := ST_MSG_SEEN + '  ' + T      // visto
        else
          T := ST_MSG_SENT + '  ' + T;     // enviado
      end;
      R := Rect(ClientWidth - S(150), Yr + S(4), ClientWidth - S(16), Yr + S(18));
      DrawText(Canvas, R, T, DT_RIGHT or DT_SINGLELINE or DT_NOPREFIX or DT_VCENTER);
      if Life > 0 then begin
        TimeW := MeasureText(Canvas, T, 2000, DT_SINGLELINE).cx;
        DrawIcon(Canvas, icClock, Bounds(R.Right - TimeW - S(15), Yr + S(5), S(11), S(11)),
          TC(tcMuted));
      end;
      Yr := Yr + S(20);
    end
    else
      Yr := Yr + S(2);

    Canvas.Font.Height := -S(13);
    Canvas.Font.Style := [];
    Canvas.Font.Color := TC(tcText);
    DrawText(Canvas, Rect(S(TEXT_LEFT), Yr, ClientWidth - S(16), Y - FTop + H),
      Text, WRAP);
  end;
end;

procedure TChatView.Add(AKind: TChatItemKind; const AName, AText: String;
  ALife: Integer; ADelayed: Boolean);
var
  L: Integer;
  AtEnd: Boolean;
begin
  AtEnd := FTop >= MaxTop - S(40);
  L := Length(FItems);
  SetLength(FItems, L + 1);
  with FItems[L] do begin
    Kind := AKind;
    Name := AName;
    Text := AText;
    Time := Now;
    Life := ALife;
    Delayed := ADelayed;
    Expires := 0;
    // the own messages start now, received ones when they have been read
    if (Life > 0) and (Kind <> ckBuddy) and not Delayed then
      Expires := Now + Life / SecsPerDay;
  end;
  Layout;
  if AtEnd or (AKind = ckMe) then ScrollTo(MaxInt) else Invalidate;
end;

procedure TChatView.StartCountdown(AKind: TChatItemKind);
var
  I: Integer;
begin
  for I := 0 to High(FItems) do with FItems[I] do
    if Kind = AKind then begin
      if (Life > 0) and (Expires = 0) then Expires := Now + Life / SecsPerDay;
      if Delayed then begin
        Delayed := False;
        Invalidate;
      end;
    end;
end;

procedure TChatView.MarkSeen;
var
  I: Integer;
  DidChange: Boolean;
begin
  DidChange := False;
  for I := 0 to High(FItems) do with FItems[I] do
    if (Kind = ckMe) and not Delayed and not Seen then begin
      Seen := True;
      DidChange := True;
    end;
  if DidChange then Invalidate;
end;

procedure TChatView.Wipe(I: Integer);
begin
  with FItems[I] do begin
    if Text <> '' then begin
      // only if nobody else is using this string, they need their own copy
      if StringRefCount(Text) = 1 then FillChar(Text[1], Length(Text), 0);
      Text := '';
    end;
    Name := '';
  end;
end;

function TChatView.RemoveExpired: Boolean;
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to High(FItems) do
    if (FItems[I].Expires > 0) and (Now >= FItems[I].Expires) then
      Wipe(I)
    else begin
      if N <> I then FItems[N] := FItems[I];
      Inc(N);
    end;
  Result := N < Length(FItems);
  if not Result then exit;
  SetLength(FItems, N);
  Layout;
  ScrollTo(FTop);
end;

procedure TChatView.Clear;
var
  I: Integer;
begin
  for I := 0 to High(FItems) do Wipe(I);
  SetLength(FItems, 0);
  FHeight := 0;
  FTop := 0;
  if not (csDestroying in ComponentState) then Invalidate;
end;

function TChatView.LastText: String;
var
  I: Integer;
begin
  for I := High(FItems) downto 0 do
    if FItems[I].Kind <> ckNotice then exit(FItems[I].Text);
  Result := '';
end;

function TChatView.ItemAsText(I: Integer): String;
begin
  with FItems[I] do begin
    Result := FormatDateTime('(hh:nn:ss) ', Time);
    if Kind = ckNotice then
      Result := Result + '[' + Text + ']'
    else
      Result := Result + Name + ': ' + Text;
  end;
end;

procedure TChatView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
  M: TMenuItem;
  P: TPoint;
begin
  if (Button <> mbRight) or (Length(FItems) = 0) then begin
    inherited MouseUp(Button, Shift, X, Y);
    exit;
  end;
  FMenuItem := -1;
  for I := 0 to High(FItems) do
    if (Y + FTop >= FItems[I].Y) and (Y + FTop < FItems[I].Y + FItems[I].H) then
      FMenuItem := I;
  FMenu.Items.Clear;
  if FMenuItem >= 0 then begin
    M := TMenuItem.Create(FMenu);
    M.Caption := CPOP_COPY;
    M.OnClick := @DoCopy;
    FMenu.Items.Add(M);
  end;
  M := TMenuItem.Create(FMenu);
  M.Caption := CPOP_COPY_ALL;
  M.OnClick := @DoCopyAll;
  FMenu.Items.Add(M);
  P := ClientToScreen(Classes.Point(X, Y));
  FMenu.PopUp(P.X, P.Y);
end;

procedure TChatView.DoCopy(Sender: TObject);
begin
  if FMenuItem <= High(FItems) then Clipboard.AsText := FItems[FMenuItem].Text;
end;

procedure TChatView.DoCopyAll(Sender: TObject);
var
  I: Integer;
  T: String = '';
begin
  for I := 0 to High(FItems) do T := T + ItemAsText(I) + LineEnding;
  Clipboard.AsText := T;
end;

end.
