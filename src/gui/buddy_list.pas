{ TorChat - the contact list. License: GPL version 3 or later }
unit buddy_list;

{$mode objfpc}{$H+}

interface

uses
  Windows, LCLType, Classes, SysUtils, Controls, Graphics, tc_interface, ui;

type
  TBuddyEvent = procedure(ABuddy: IBuddy) of object;
  TBuddyInfo = procedure(ABuddy: IBuddy; out AText: String; out AUnread: Integer) of object;

  { TBuddyList }
  TBuddyList = class(TUIScrollView)
  strict private
    FIDs: TStringList;
    FSelected: String;
    FHot: Integer;
    function RowHeight: Integer;
    procedure SetSelected(const AID: String);
  protected
    function ContentHeight: Integer; override;
    procedure PaintContent; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    Client: IClient;
    Compact: Boolean;
    OnOpen, OnMenu: TBuddyEvent;
    OnInfo: TBuddyInfo;
    OnHot: TNotifyEvent;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetBuddies(AIDs: TStringList);
    function IndexAt(Y: Integer): Integer;
    function BuddyAt(AIndex: Integer): IBuddy;
    property Selected: String read FSelected write SetSelected;
    property Hot: Integer read FHot;
  end;

implementation

uses
  client_object, gui_util;

{ TBuddyList }

constructor TBuddyList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIDs := TStringList.Create;
  FHot := -1;
  Back := tcSidebar;
  TabStop := True;
end;

destructor TBuddyList.Destroy;
begin
  FIDs.Free;
  inherited Destroy;
end;

procedure TBuddyList.SetBuddies(AIDs: TStringList);
begin
  if not FIDs.Equals(AIDs) then begin
    FIDs.Assign(AIDs);
    FHot := -1;
    if Assigned(OnHot) then OnHot(Self);
  end;
  Invalidate;
end;

function TBuddyList.ContentHeight: Integer;
begin
  Result := FIDs.Count * RowHeight + S(8);
end;

function TBuddyList.RowHeight: Integer;
begin
  if Compact then Result := S(38) else Result := S(62);
end;

function TBuddyList.IndexAt(Y: Integer): Integer;
begin
  Result := (Y + FTop - S(4)) div RowHeight;
  if (Y + FTop < S(4)) or (Result >= FIDs.Count) then Result := -1;
end;

function TBuddyList.BuddyAt(AIndex: Integer): IBuddy;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < FIDs.Count) and Assigned(Client) then
    Result := Client.Roster.ByID(FIDs[AIndex]);
end;

procedure TBuddyList.SetSelected(const AID: String);
var
  Y: Integer;
begin
  FSelected := AID;
  Y := FIDs.IndexOf(AID);
  if Y >= 0 then begin
    Y := Y * RowHeight;
    if Y < FTop then ScrollTo(Y)
    else if Y + RowHeight + S(8) > FTop + ClientHeight then
      ScrollTo(Y + RowHeight + S(8) - ClientHeight);
  end;
  Invalidate;
end;

procedure TBuddyList.PaintContent;
var
  I, X, Right, Unread, Av, Cy: Integer;
  R: TRect;
  Bg: TThemeColor;
  Buddy: IBuddy;
  T: String;
begin
  for I := 0 to FIDs.Count - 1 do begin
    R := Rect(S(6), S(4) + I * RowHeight - FTop, ClientWidth - S(8), 0);
    R.Bottom := R.Top + RowHeight - S(2);
    if (R.Bottom < 0) or (R.Top > ClientHeight) then continue;
    Buddy := BuddyAt(I);
    if not Assigned(Buddy) then continue;
    Bg := tcSidebar;
    if FIDs[I] = FSelected then Bg := tcSelected
    else if I = FHot then Bg := tcHover;
    if Bg <> tcSidebar then FillRound(Canvas, R, S(8), TC(Bg));
    if Focused and (Bg = tcSelected) then
      FrameRound(Canvas, R, S(8), TC(tcAccent), 1.5);

    Cy := (R.Top + R.Bottom) div 2;
    if Compact then Av := S(22) else Av := S(40);
    X := R.Left + S(10);
    if Compact then begin
      FillCircle(Canvas, X + S(4), Cy, S(5), StatusColor(Buddy.Status));
      X := X + S(18);
    end
    else begin
      DrawAvatar(Canvas, X, R.Top + S(10), Av, Buddy.AvatarData, Buddy.AvatarAlphaData,
        BuddyName(Buddy), Buddy.ID);
      FillCircle(Canvas, X + S(35), R.Top + S(45), S(7), TC(Bg));
      FillCircle(Canvas, X + S(35), R.Top + S(45), S(5), StatusColor(Buddy.Status));
      X := X + S(52);
    end;

    T := '';
    Unread := 0;
    if Assigned(OnInfo) then OnInfo(Buddy, T, Unread);
    Right := R.Right - S(8);
    Canvas.Font := Font;
    if Unread > 0 then begin
      FillCircle(Canvas, Right - S(10), Cy, S(10), TC(tcAccent));
      Canvas.Font.Height := -S(11);
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := TC(tcOnAccent);
      DrawText(Canvas, Rect(Right - S(22), R.Top, Right + S(2), R.Bottom),
        IntToStr(Unread), DT_CENTER or DT_VCENTER or DT_SINGLELINE);
      Dec(Right, S(28));
    end;

    if Compact then begin
      Canvas.Font.Height := -S(13);
      Canvas.Font.Style := [];
      Canvas.Font.Color := TC(tcText);
      DrawText(Canvas, Rect(X, R.Top, Right, R.Bottom), BuddyName(Buddy),
        TEXT_LINE);
    end
    else begin
      Canvas.Font.Height := -S(13);
      Canvas.Font.Style := [fsBold];
      Canvas.Font.Color := TC(tcText);
      DrawText(Canvas, Rect(X, R.Top + S(9), Right, R.Top + S(30)), BuddyName(Buddy), TEXT_LINE);
      Canvas.Font.Height := -S(12);
      Canvas.Font.Style := [];
      Canvas.Font.Color := TC(tcMuted);
      DrawText(Canvas, Rect(X, R.Top + S(30), Right, R.Top + S(49)), T, TEXT_LINE);
    end;
  end;
end;

procedure TBuddyList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Buddy: IBuddy;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Dragging then exit;
  Buddy := BuddyAt(IndexAt(Y));
  if (Button = mbLeft) and Assigned(Buddy) and Assigned(OnOpen) then OnOpen(Buddy);
  if (Button = mbRight) and Assigned(OnMenu) then OnMenu(Buddy);
end;

procedure TBuddyList.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  I: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  I := IndexAt(Y);
  if I = FHot then exit;
  FHot := I;
  if Assigned(OnHot) then OnHot(Self);
  Invalidate;
end;

procedure TBuddyList.MouseLeave;
begin
  inherited MouseLeave;
  FHot := -1;
  if Assigned(OnHot) then OnHot(Self);
  Invalidate;
end;

procedure TBuddyList.KeyDown(var Key: Word; Shift: TShiftState);
var
  I: Integer;
begin
  I := FIDs.IndexOf(FSelected);
  case Key of
    VK_DOWN: if I < FIDs.Count - 1 then Selected := FIDs[I + 1];
    VK_UP: if I > 0 then Selected := FIDs[I - 1];
    VK_RETURN: if (I >= 0) and Assigned(OnOpen) then OnOpen(BuddyAt(I));
    VK_APPS: if (I >= 0) and Assigned(OnMenu) then OnMenu(BuddyAt(I));
  else
    inherited KeyDown(Key, Shift);
    exit;
  end;
  Key := 0;
end;

procedure TBuddyList.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TBuddyList.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

end.
