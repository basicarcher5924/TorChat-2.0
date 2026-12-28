{ TorChat - one conversation: header, messages and input field.
  License: GPL version 3 or later }
unit chat_panel;

{$mode objfpc}{$H+}

interface

uses
  Windows, LCLType, Classes, SysUtils, Math, Forms, Controls, Graphics, StdCtrls,
  Menus, tc_interface, ui, chat_view;

type
  { TChatPanel }
  TChatPanel = class(TUIPanel)
  strict private
    FBuddy: IBuddy;
    FHeader, FBottom: TUIPanel;
    FView: TChatView;
    FField: TUIField;
    FInput: TMemo;
    FDestroyButton, FMenuButton, FFileButton, FSendButton: TUIButton;
    FTimerMenu: TPopupMenu;
    FUnread: Integer;
    procedure DoSend(Sender: TObject);
    procedure DoSendFile(Sender: TObject);
    procedure DoMenu(Sender: TObject);
    procedure DoDestroyMenu(Sender: TObject);
    procedure DoDestroyNow(Sender: TObject);
    procedure DoTimer(Sender: TObject);
    procedure DoInputKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DoInputChange(Sender: TObject);
    procedure DoPaintHeader(Sender: TObject);
    procedure DoHeaderResize(Sender: TObject);
    procedure DoBottomResize(Sender: TObject);
    procedure Line(AKind: TChatItemKind; const AName, AText: String; ADelayed: Boolean = False);
  public
    Host: TCustomForm;
    constructor Create(AOwner: TComponent; AParent: TWinControl; ABuddy: IBuddy); reintroduce;
    procedure MessageReceived(const AText: String; AIsReading: Boolean);
    procedure Notice(const AText: String; ALife: Integer = 0);
    procedure UpdateBuddy;
    procedure MarkRead;
    procedure MarkSeen;
    procedure DelayedSent;
    function RemoveExpired: Boolean;
    procedure ClearAll;
    procedure FocusInput;
    function LastText: String;
    property Buddy: IBuddy read FBuddy;
    property Unread: Integer read FUnread;
  end;

function TimerText(ASeconds: Integer): String;

implementation

uses
  gui_util, language, client_object, history, main;

const
  Timers: array[0..4] of Integer = (0, 30, 300, 3600, 86400);

function TimerText(ASeconds: Integer): String;
begin
  case ASeconds of
    0: Result := SD_TIMER_OFF;
    30: Result := SD_TIMER_30S;
    300: Result := SD_TIMER_5M;
    3600: Result := SD_TIMER_1H;
    86400: Result := SD_TIMER_1D;
  else
    Result := Format(SD_TIMER_OTHER, [ASeconds]);
  end;
end;

{ TChatPanel }

constructor TChatPanel.Create(AOwner: TComponent; AParent: TWinControl; ABuddy: IBuddy);

  function Button(AParent: TWinControl; AKind: TUIButtonKind; AIcon: TUIIcon;
    const ACaption, AHint: String; AClick: TNotifyEvent): TUIButton;
  begin
    Result := TUIButton.Create(Self);
    Result.Parent := AParent;
    Result.Kind := AKind;
    Result.Icon := AIcon;
    Result.Caption := ACaption;
    Result.Hint := AHint;
    Result.ShowHint := AHint <> '';
    Result.Back := tcSidebar;
    Result.OnClick := AClick;
    Result.SetBounds(0, 0, S(38), S(38));
  end;

begin
  inherited Create(AOwner);
  FBuddy := ABuddy;
  Visible := False;
  Parent := AParent;
  Align := alClient;
  Back := tcWindow;

  FHeader := TUIPanel.Create(Self);
  FHeader.Parent := Self;
  FHeader.Height := S(64);
  FHeader.Align := alTop;
  FHeader.Back := tcSidebar;
  FHeader.LineBottom := True;
  FHeader.OnPaintMore := @DoPaintHeader;
  FHeader.OnResize := @DoHeaderResize;
  {$IFDEF TORCHAT2}
  FMenuButton := Button(FHeader, bkGhost, icMenu, '', MPOP_MENU, @DoMenu);
  FDestroyButton := FMenuButton;
  {$ELSE}
  FDestroyButton := Button(FHeader, bkDangerGhost, icBomb, '', SD_BUTTON, @DoDestroyMenu);
  FMenuButton := Button(FHeader, bkGhost, icMenu, '', MPOP_MENU, @DoMenu);
  {$ENDIF}

  FBottom := TUIPanel.Create(Self);
  FBottom.Parent := Self;
  FBottom.Height := S(62);
  FBottom.Align := alBottom;
  FBottom.Back := tcSidebar;
  FBottom.LineTop := True;
  FBottom.OnResize := @DoBottomResize;
  FFileButton := Button(FBottom, bkGhost, icFile, '', MPOP_SEND_FILE, @DoSendFile);
  FField := TUIField.Create(Self);
  FField.Parent := FBottom;
  FField.Back := tcSidebar;
  FInput := TMemo.Create(Self);
  FInput.Font.Height := -S(13);
  FInput.ScrollBars := ssNone;
  FInput.WantTabs := False;
  FField.Attach(FInput, True);
  FInput.OnKeyDown := @DoInputKey;
  FInput.OnChange := @DoInputChange;
  FSendButton := Button(FBottom, bkPrimary, icSend, '', CBTN_SEND, @DoSend);

  FView := TChatView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;

  FTimerMenu := TPopupMenu.Create(Self);
  ApplyTheme(Self);
  if LogIsActive(FBuddy) then
    Notice(Format(LOG_IS_ACTIVATED, [LogFileName(FBuddy)]))
  else if LogExists(FBuddy) then
    Notice(Format(LOG_IS_STOPPED_OLD_LOG_FOUND, [LogFileName(FBuddy)]));
  if ChatTimer(FBuddy) > 0 then
    Notice(SD_TIMER_TITLE + ' ' + TimerText(ChatTimer(FBuddy)));
end;

procedure TChatPanel.Line(AKind: TChatItemKind; const AName, AText: String; ADelayed: Boolean);
begin
  FView.Add(AKind, AName, AText, ChatTimer(FBuddy), ADelayed);
  if ADelayed then
    LogWrite(FBuddy, AName + ': [' + NOTICE_DELAYED + '] ' + AText)
  else
    LogWrite(FBuddy, AName + ': ' + AText);
end;

procedure TChatPanel.Notice(const AText: String; ALife: Integer);
begin
  FView.Add(ckNotice, '', AText, ALife);
end;

procedure TChatPanel.MessageReceived(const AText: String; AIsReading: Boolean);
begin
  Line(ckBuddy, BuddyName(FBuddy), AText);
  Inc(FUnread);
  if AIsReading then MarkRead;
end;

procedure TChatPanel.MarkRead;
begin
  // we have just read the buddy's messages: let it know ("seen"), but only if
  // there really were unread messages, so we do not spam on every chat switch
  if FUnread > 0 then FBuddy.SendMessageSeen;
  FUnread := 0;
  FView.StartCountdown(ckBuddy);
end;

procedure TChatPanel.MarkSeen;
begin
  FView.MarkSeen;
end;

procedure TChatPanel.DelayedSent;
begin
  FView.StartCountdown(ckMe);
end;

function TChatPanel.RemoveExpired: Boolean;
begin
  Result := FView.RemoveExpired;
end;

procedure TChatPanel.ClearAll;
begin
  FView.Clear;
  FUnread := 0;
end;

function TChatPanel.LastText: String;
begin
  Result := FView.LastText;
end;

procedure TChatPanel.FocusInput;
begin
  if FInput.CanFocus then FInput.SetFocus;
end;

procedure TChatPanel.DoSend(Sender: TObject);
var
  T, Me: String;
begin
  T := Trim(FInput.Text);
  if T = '' then exit;
  FInput.Clear;
  FocusInput;
  Me := FBuddy.Client.Config.GetString('ProfileName');
  if Me = '' then Me := MYSELF;
  if (OfflineCount(FBuddy) = 0) and not FMain.MustWait(FBuddy) and FBuddy.SendIM(T) then
    Line(ckMe, Me, T)
  else begin
    OfflineAdd(FBuddy, T);
    Line(ckMe, Me, T, True);
  end;
  FMain.RefreshList;
end;

procedure TChatPanel.DoSendFile(Sender: TObject);
begin
  FMain.SendFileDialog(FBuddy);
end;

procedure TChatPanel.DoMenu(Sender: TObject);
begin
  FMain.ShowMenuBelow(FMenuButton, FBuddy);
end;

procedure TChatPanel.DoDestroyMenu(Sender: TObject);
var
  I, Current: Integer;
  Known: Boolean = False;
  P: TPoint;
begin
  Current := ChatTimer(FBuddy);
  FTimerMenu.Items.Clear;
  AddItem(FTimerMenu, SD_NOW, @DoDestroyNow);
  AddItem(FTimerMenu, '-', nil);
  AddItem(FTimerMenu, SD_TIMER_TITLE, nil, False);
  for I in Timers do begin
    AddItem(FTimerMenu, TimerText(I), @DoTimer, True, I, I = Current);
    if I = Current then Known := True;
  end;
  if not Known then AddItem(FTimerMenu, TimerText(Current), nil, True, Current, True);
  P := FDestroyButton.ClientToScreen(Classes.Point(0, FDestroyButton.Height + S(4)));
  FTimerMenu.PopUp(P.X, P.Y);
end;

procedure TChatPanel.DoDestroyNow(Sender: TObject);
begin
  FMain.AskDestroy(FBuddy);
end;

procedure TChatPanel.DoTimer(Sender: TObject);
begin
  FMain.SetTimer(FBuddy, (Sender as TMenuItem).Tag);
end;

procedure TChatPanel.DoInputKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and not (ssShift in Shift) then begin
    Key := 0;
    DoSend(nil);
  end
  else if Key = VK_ESCAPE then begin
    Key := 0;
    if Assigned(Host) then Host.Close else FMain.OpenChat(nil);
  end;
end;

procedure TChatPanel.DoInputChange(Sender: TObject);
var
  N: Integer;
begin
  // the input field grows up to six lines
  N := 1;
  if FInput.HandleAllocated then
    N := EnsureRange(SendMessageW(FInput.Handle, EM_GETLINECOUNT, 0, 0), 1, 6);
  N := S(62) + (N - 1) * S(18);
  if FBottom.Height <> N then FBottom.Height := N;
end;

procedure TChatPanel.DoHeaderResize(Sender: TObject);
var
  X: Integer;
begin
  X := FHeader.Width - S(12) - FMenuButton.Width;
  FMenuButton.SetBounds(X, S(13), S(38), S(38));
  {$IFNDEF TORCHAT2}
  FDestroyButton.SetBounds(X - S(6) - FDestroyButton.Width, S(13), FDestroyButton.Width, S(38));
  {$ENDIF}
  FHeader.Invalidate;
end;

procedure TChatPanel.DoBottomResize(Sender: TObject);
var
  Y: Integer;
begin
  Y := FBottom.Height - S(50);
  FFileButton.SetBounds(S(12), Y, S(38), S(38));
  FSendButton.SetBounds(FBottom.Width - S(50), Y, S(38), S(38));
  FField.SetBounds(S(56), S(12), FBottom.Width - S(114), FBottom.Height - S(24));
end;

procedure TChatPanel.DoPaintHeader(Sender: TObject);
var
  C: TCanvas;
  R: TRect;
  T: String;
begin
  C := FHeader.Canvas;
  DrawAvatar(C, S(16), S(12), S(40), FBuddy.AvatarData, FBuddy.AvatarAlphaData,
    BuddyName(FBuddy), FBuddy.ID);
  R := Rect(S(68), S(12), FDestroyButton.Left - S(8), S(34));
  C.Font := Font;
  C.Font.Height := -S(15);
  C.Font.Style := [fsBold];
  C.Font.Color := TC(tcText);
  DrawText(C, R, BuddyName(FBuddy), TEXT_LINE);
  C.Font.Height := -S(12);
  C.Font.Style := [];
  C.Font.Color := TC(tcMuted);
  FillCircle(C, S(72), S(43), S(4), StatusColor(FBuddy.Status));
  T := StatusText(FBuddy.Status);
  R := Rect(S(82), S(34), R.Right, S(52));
  DrawText(C, R, T, TEXT_LINE);
  if ChatTimer(FBuddy) > 0 then begin
    R.Left := R.Left + MeasureText(C, T, 2000, DT_SINGLELINE).cx + S(12);
    if R.Left + S(60) < R.Right then begin
      DrawIcon(C, icClock, Bounds(R.Left, S(37), S(13), S(13)), TC(tcDanger));
      R.Left := R.Left + S(17);
      C.Font.Color := TC(tcDanger);
      DrawText(C, R, TimerText(ChatTimer(FBuddy)), TEXT_LINE);
    end;
  end;
end;

procedure TChatPanel.UpdateBuddy;
begin
  FHeader.Invalidate;
end;

end.
