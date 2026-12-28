{ TorChat - small info window, used for notifications and as the mouse hover
  popup of the buddy list. We draw it ourselves because the notifications of
  Windows would be recorded by the operating system.
  License: GPL version 3 or later }
unit popup;

{$mode objfpc}{$H+}

interface

uses
  Windows, LCLType, Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, Math,
  tc_interface, ui;

type
  { TInfoPopup }
  TInfoPopup = class(TCustomForm)
  strict private
    FTitle, FText: String;
    FRGB, FAlpha: String;
    FTimer: TTimer;
    FShown: Boolean;
    procedure OnTimeout(Sender: TObject);
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure Paint; override;
    procedure Click; override;
  public
    BuddyID: String;
    OnBuddyClick: procedure(const ABuddyID: String) of object;
    constructor Create(AOwner: TComponent); override;
    procedure Popup(ABuddy: IBuddy; const ATitle, AText: String; X, Y: Integer);
    procedure Notify(ABuddy: IBuddy; const ATitle, AText: String);
    procedure Dismiss;
    property Shown: Boolean read FShown;
  end;

implementation

uses
  gui_util;

{ TInfoPopup }

constructor TInfoPopup.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  BorderStyle := bsNone;
  ShowInTaskBar := stNever;
  DoubleBuffered := True;
  Font.Name := 'Segoe UI';
  Font.Height := -S(12);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 8000;
  FTimer.OnTimer := @OnTimeout;
end;

procedure TInfoPopup.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.Style := WS_POPUP;
  Params.ExStyle := WS_EX_TOPMOST or WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE;
  Params.WndParent := 0;
end;

procedure TInfoPopup.Popup(ABuddy: IBuddy; const ATitle, AText: String; X, Y: Integer);
var
  R: TRect;
  W, H, TextX: Integer;
  M: TRect;
begin
  BuddyID := ABuddy.ID;
  FTitle := ATitle;
  FText := AText;
  FRGB := ABuddy.AvatarData;
  FAlpha := ABuddy.AvatarAlphaData;
  HandleNeeded;
  ThemeWindow(Handle, True);
  TextX := S(70);
  W := S(350);
  Canvas.Font := Font;
  R := Rect(0, 0, W - TextX - S(10), S(200));
  DrawTextW(Canvas.Handle, PWideChar(UTF8Decode(FText)), -1, R,
    DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX or DT_EDITCONTROL);
  H := Max(S(34) + Min(R.Bottom, S(200)) + S(14), S(68));
  M := Screen.WorkAreaRect;
  if X = MaxInt then X := M.Right - W - S(12);
  if Y = MaxInt then Y := M.Bottom - H - S(12);
  if X + W > M.Right then X := M.Right - W;
  if Y + H > M.Bottom then Y := M.Bottom - H;
  // not using Visible, this would steal the focus
  SetBounds(X, Y, W, H);
  Windows.SetWindowPos(Handle, HWND_TOPMOST, X, Y, W, H,
    SWP_NOACTIVATE or SWP_SHOWWINDOW);
  Windows.InvalidateRect(Handle, nil, True);
  FShown := True;
end;

procedure TInfoPopup.Notify(ABuddy: IBuddy; const ATitle, AText: String);
begin
  Popup(ABuddy, ATitle, AText, MaxInt, MaxInt);
  Cursor := crHandPoint;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TInfoPopup.Dismiss;
begin
  FTimer.Enabled := False;
  if FShown then Windows.ShowWindow(Handle, SW_HIDE);
  FShown := False;
end;

procedure TInfoPopup.OnTimeout(Sender: TObject);
begin
  Dismiss;
end;

procedure TInfoPopup.Click;
var
  ID: String;
begin
  ID := BuddyID;
  Dismiss;
  if Assigned(OnBuddyClick) then OnBuddyClick(ID);
end;

procedure TInfoPopup.Paint;
var
  R: TRect;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(tcCard);
  Canvas.FillRect(ClientRect);
  FrameRound(Canvas, ClientRect, S(8), TC(tcBorder));
  DrawAvatar(Canvas, S(14), S(14), S(42), FRGB, FAlpha, FTitle, BuddyID);
  Canvas.Font := Font;
  Canvas.Font.Color := TC(tcText);
  Canvas.Font.Height := -S(13);
  Canvas.Font.Style := [fsBold];
  R := Rect(S(70), S(12), ClientWidth - S(10), S(32));
  ui.DrawText(Canvas, R, FTitle, TEXT_LINE);
  Canvas.Font.Height := -S(12);
  Canvas.Font.Color := TC(tcMuted);
  Canvas.Font.Style := [];
  R := Rect(S(70), S(34), ClientWidth - S(10), ClientHeight - S(8));
  ui.DrawText(Canvas, R, FText, TEXT_WRAP or DT_END_ELLIPSIS);
end;

end.
