{ TorChat - Main window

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
unit main;

{$mode objfpc}{$H+}

interface

uses
  Windows, LCLType, LMessages, Classes, SysUtils, Math, Forms, Controls, Graphics,
  ExtCtrls, Menus, Dialogs, Clipbrd,
  tc_interface, client_object, popup, ui, buddy_list, chat_panel;

type
  { TFMain }
  TFMain = class(TUIForm)
  strict private
    FClient: TGuiClient;
    FSide, FMe, FInfo, FWelcome: TUIPanel;
    FList: TBuddyList;
    FAddButton, FMenuButton, FCopyButton, FWelcomeAdd, FBurnAllButton: TUIButton;
    FChats: TFPList;
    FClassic: Boolean;
    { requests sent over the current connection but not yet confirmed. They
      stay pending in the config and are repeated after a new connection }
    FAsked: TStringList;
    FCurrent: TChatPanel;
    FInfoText: String;
    FPumpTimer, FSlowTimer: TTimer;
    FTray: TTrayIcon;
    FMenu, FTrayMenu, FStatusMenu: TPopupMenu;
    FNotify, FHover: TInfoPopup;
    FHoverTicks: Integer;
    FBlink: Boolean;
    FThemeTicks: Integer;
    FQuitting: Boolean;
    FCloseHintDone: Boolean;
    FTrayState: Integer;
    FInfoOverride: String;
    FInfoTicks: Integer;
    FMenuID: String; // the contact that the menu belongs to
    function SelectedBuddy: IBuddy;
    function FindChat(ABuddy: IBuddy): TChatPanel;
    function GetChat(ABuddy: IBuddy): TChatPanel;
    function IsReading(AChat: TChatPanel): Boolean;
    procedure CloseChat(AChat: TChatPanel);
    procedure DestroyLocal(ABuddy: IBuddy);
    procedure DestroyChat(ABuddy: IBuddy);
    procedure SyncDestroy(ABuddy: IBuddy);
    procedure ConnectionLost(ABuddy: IBuddy);
    function Forget(const ACommand: String; ABuddy: IBuddy): Boolean;
    procedure TellInChat(ABuddy: IBuddy; const AText: String);
    function HasUnread: Boolean;
    procedure BuildMenu(AMenu: TPopupMenu; ABuddy: IBuddy);
    procedure BuildTrayMenu(Sender: TObject);
    procedure AddStatusItems(AMenu: TPopupMenu);
    procedure ShowMenuAt(P: TPoint; ABuddy: IBuddy);
    procedure DoPump(Sender: TObject);
    procedure DoSlowTimer(Sender: TObject);
    procedure DoBuddyInfo(ABuddy: IBuddy; out AText: String; out AUnread: Integer);
    procedure DoBuddyMenu(ABuddy: IBuddy);
    procedure DoHot(Sender: TObject);
    procedure DoListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DoPaintMe(Sender: TObject);
    procedure DoPaintInfo(Sender: TObject);
    procedure DoPaintWelcome(Sender: TObject);
    procedure DoWelcomeResize(Sender: TObject);
    procedure DoMeClick(Sender: TObject);
    procedure DoDropFiles(Sender: TObject; const FileNames: array of String);
    procedure DoTrayStatus(Sender: TObject);
    procedure DoTrayClick(Sender: TObject);
    procedure DoMenuButton(Sender: TObject);
    procedure DoCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure DoChat(Sender: TObject);
    procedure DoSendFile(Sender: TObject);
    procedure DoEdit(Sender: TObject);
    procedure DoDelete(Sender: TObject);
    procedure DoShowOffline(Sender: TObject);
    procedure DoClearOffline(Sender: TObject);
    procedure DoLogStart(Sender: TObject);
    procedure DoLogStop(Sender: TObject);
    procedure DoLogDelete(Sender: TObject);
    procedure DoDestroy(Sender: TObject);
    procedure DoDestroyAll(Sender: TObject);
    procedure DoPanicMenu(Sender: TObject);
    procedure DoPanicWipe;
    procedure DoAdd(Sender: TObject);
    procedure DoCopyID(Sender: TObject);
    procedure DoProfile(Sender: TObject);
    procedure DoSettings(Sender: TObject);
    procedure DoAbout(Sender: TObject);
    procedure DoQuit(Sender: TObject);
    procedure OpenChatByID(const AID: String);
    procedure UpdateInfo;
    procedure UpdateTray;
    procedure SetOwnStatus(AStatus: TTorchatStatus);
    procedure ShowHover;
    procedure ToggleVisible;
    procedure ShowMain;
  protected
    procedure WndProc(var TheMessage: TLMessage); override;
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
    procedure RefreshList;
    procedure BuddyChanged(ABuddy: IBuddy);
    procedure BuddyStatusChanged(ABuddy: IBuddy);
    procedure BuddyRemoved(ABuddy: IBuddy);
    procedure MessageReceived(ABuddy: IBuddy; const AText: String);
    procedure MessageSeen(ABuddy: IBuddy);
    procedure FileReceived(ABuddy: IBuddy; const AID, AFileName: String; AFileSize: Int64; ABlockSize: Integer);
    procedure SendFile(ABuddy: IBuddy; const AFileName: String);
    procedure SendFileDialog(ABuddy: IBuddy);
    procedure OpenChat(ABuddy: IBuddy); // nil: back to the welcome page
    procedure ShowMenuBelow(AControl: TControl; ABuddy: IBuddy);
    procedure AskDestroy(ABuddy: IBuddy);
    procedure SetTimer(ABuddy: IBuddy; ASeconds: Integer);
    { new messages must not overtake a request to destroy the older ones }
    function MustWait(ABuddy: IBuddy): Boolean;
    { and by the other side, False if we don't allow it }
    function DestroyRequested(ABuddy: IBuddy): Boolean;
    function TimerRequested(ABuddy: IBuddy; ASeconds: Integer): Boolean;
    procedure DestroyReply(ABuddy: IBuddy; const ACommand: String; AResult: TDestroyResult);
    property Client: TGuiClient read FClient;
  end;

var
  FMain: TFMain;
  ProfileName: String = '';
  WM_SHOW_TORCHAT: UINT = 0; // sent by a second instance
  WM_QUIT_TORCHAT: UINT = 0; // sent by torchat.exe --quit (used by the installer)

implementation

uses
  gui_util, language, history, dialogs_tc, transfer_form, tc_filetransfer, tc_misc,
  tc_prot_destroy, tc_vault;

{ TFMain }

type
  TChatWindow = class(TUIForm)
    Panel: TChatPanel;
    procedure DoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DoActivate(Sender: TObject);
  end;

procedure TChatWindow.DoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caHide; // the conversation stays open in memory
end;

procedure TChatWindow.DoActivate(Sender: TObject);
begin
  if Assigned(Panel) and (Panel.Unread > 0) then begin
    Panel.MarkRead;
    FlashForm(Self, False);
    FMain.RefreshList;
  end;
end;

constructor TFMain.Create(TheOwner: TComponent);

  function Panel(AParent: TWinControl; AAlign: TAlign; ASize: Integer): TUIPanel;
  begin
    Result := TUIPanel.Create(Self);
    Result.Parent := AParent;
    Result.Width := S(ASize);
    Result.Height := S(ASize);
    Result.Align := AAlign;
    Result.Back := tcSidebar;
  end;

  function IconButton(AIcon: TUIIcon; const AHint: String; AX: Integer; AClick: TNotifyEvent): TUIButton;
  begin
    Result := AddButton(FMe, '', AX, 13, 38, bkGhost);
    Result.Height := Result.Width;
    Result.Icon := AIcon;
    Result.Back := tcSidebar;
    Result.Hint := AHint;
    Result.ShowHint := True;
    Result.OnClick := AClick;
  end;

begin
  inherited CreateNew(TheOwner);
  FMain := Self; // the client needs it while it is starting
  FChats := TFPList.Create;
  FAsked := TStringList.Create;
  SetupForm(Self, 940, 620);
  Constraints.MinWidth := S(660);
  Constraints.MinHeight := S(420);
  Caption := 'TorChat 2.0';
  OnCloseQuery := @DoCloseQuery;
  AllowDropFiles := True;
  OnDropFiles := @DoDropFiles;
  FTrayState := -1;

  FMenu := TPopupMenu.Create(Self);
  FStatusMenu := TPopupMenu.Create(Self);
  FTrayMenu := TPopupMenu.Create(Self);
  FTrayMenu.OnPopup := @BuildTrayMenu;

  FSide := Panel(Self, alLeft, 290);
  FSide.LineRight := True;
  FMe := Panel(FSide, alTop, 64);
  FMe.BorderSpacing.Right := 1;
  FMe.LineBottom := True;
  FMe.OnPaintMore := @DoPaintMe;
  FMe.OnClick := @DoMeClick;
  FMe.Cursor := crHandPoint;
  {$IFDEF TORCHAT2}
  FAddButton := IconButton(icPlus, MPOP_ADD_CONTACT, 202, @DoAdd);
  FMenuButton := IconButton(icMenu, MPOP_MENU, 242, @DoMenuButton);
  FBurnAllButton := FAddButton;
  {$ELSE}
  FBurnAllButton := IconButton(icFlame, SD_ALL_MENU, 162, @DoDestroyAll);
  FBurnAllButton.Kind := bkDangerGhost;
  FAddButton := IconButton(icPlus, MPOP_ADD_CONTACT, 202, @DoAdd);
  FMenuButton := IconButton(icMenu, MPOP_MENU, 242, @DoMenuButton);
  {$ENDIF}
  FInfo := Panel(FSide, alBottom, 34);
  FInfo.BorderSpacing.Right := 1;
  FInfo.LineTop := True;
  FInfo.OnPaintMore := @DoPaintInfo;

  FList := TBuddyList.Create(Self);
  FList.Parent := FSide;
  FList.BorderSpacing.Right := 1;
  FList.Align := alClient;
  FList.OnInfo := @DoBuddyInfo;
  FList.OnOpen := @OpenChat;
  FList.OnMenu := @DoBuddyMenu;
  FList.OnHot := @DoHot;
  FList.OnKeyDown := @DoListKeyDown;

  FWelcome := Panel(Self, alClient, 100);
  FWelcome.Back := tcWindow;
  FCopyButton := AddButton(FWelcome, UI_COPY_ID, 0, 0, 150, bkPrimary);
  FCopyButton.OnClick := @DoCopyID;
  FCopyButton.Icon := icCopy;
  FWelcomeAdd := AddButton(FWelcome, UI_ADD_CONTACT, 0, 0, 150);
  FWelcomeAdd.OnClick := @DoAdd;
  FWelcomeAdd.Icon := icPlus;
  FCopyButton.Width := FCopyButton.IdealWidth + S(8);
  FWelcomeAdd.Width := FWelcomeAdd.IdealWidth + S(8);
  FWelcome.OnPaintMore := @DoPaintWelcome;
  FWelcome.OnResize := @DoWelcomeResize;

  FNotify := TInfoPopup.Create(Self);
  FNotify.OnBuddyClick := @OpenChatByID;
  FHover := TInfoPopup.Create(Self);
  FHover.OnBuddyClick := @OpenChatByID;

  FTray := TTrayIcon.Create(Self);
  FTray.Hint := 'TorChat 2.0';
  FTray.PopUpMenu := FTrayMenu;
  FTray.OnClick := @DoTrayClick;

  FClient := TGuiClient.Create(nil, ProfileName);
  FList.Client := FClient;
  {$IFDEF TORCHAT2}
  FClassic := True;
  {$ELSE}
  FClassic := FClient.Config.GetInt('GuiClassic', 0) = 1;
  {$ENDIF}
  PanicHandler := @DoPanicWipe;
  if FClassic then begin
    FList.Compact := True;
    FWelcome.Visible := False;
    FSide.Align := alClient;
    FSide.LineRight := False;
    Constraints.MinWidth := S(220);
    Constraints.MinHeight := S(360);
    ClientWidth := S(300);
    ClientHeight := S(560);
    Position := poScreenCenter;
  end;
  FClient.SetStatus(TORCHAT_AVAILABLE);
  ActiveControl := FList;
  ApplyTheme(Self);
  RefreshList;
  UpdateInfo;
  UpdateTray;
  FTray.Show;

  FPumpTimer := TTimer.Create(Self);
  FPumpTimer.Interval := 30;
  FPumpTimer.OnTimer := @DoPump;
  FSlowTimer := TTimer.Create(Self);
  FSlowTimer.Interval := 500;
  FSlowTimer.OnTimer := @DoSlowTimer;
end;

destructor TFMain.Destroy;
var
  I: Integer;
begin
  FPumpTimer.Enabled := False;
  FSlowTimer.Enabled := False;
  FTray.Hide;
  for I := Screen.CustomFormCount - 1 downto 0 do
    if Screen.CustomForms[I] is TTransferForm then
      TTransferForm(Screen.CustomForms[I]).Detach;
  // these are holding references to the buddies
  FCurrent := nil;
  for I := FChats.Count - 1 downto 0 do TChatPanel(FChats[I]).Free;
  FChats.Clear;
  FList.Client := nil;
  FreeAndNil(FClient);
  inherited Destroy;
  FreeAndNil(FChats);
  FreeAndNil(FAsked);
end;

procedure TFMain.WndProc(var TheMessage: TLMessage);
begin
  if (WM_SHOW_TORCHAT <> 0) and (TheMessage.Msg = WM_SHOW_TORCHAT) then begin
    ShowMain;
    TheMessage.Result := 0;
  end
  else if (WM_QUIT_TORCHAT <> 0) and (TheMessage.Msg = WM_QUIT_TORCHAT) then begin
    FQuitting := True;
    TheMessage.Result := 0;
    Application.Terminate;
  end
  else
    inherited WndProc(TheMessage);
end;

procedure TFMain.DoPump(Sender: TObject);
begin
  FClient.Pump;
end;

procedure TFMain.DoSlowTimer(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
  I: Integer;
begin
  FBlink := not FBlink;
  if FInfoTicks > 0 then Dec(FInfoTicks);
  UpdateInfo;
  UpdateTray;

  for I := 0 to FChats.Count - 1 do
    if (TChatPanel(FChats[I]).Unread > 0) and IsReading(TChatPanel(FChats[I])) then begin
      TChatPanel(FChats[I]).MarkRead;
      if Assigned(TChatPanel(FChats[I]).Host) then
        FlashForm(TChatPanel(FChats[I]).Host, False)
      else
        FlashForm(Self, False);
      RefreshList;
    end;
  for I := 0 to FChats.Count - 1 do
    if TChatPanel(FChats[I]).RemoveExpired then FList.Invalidate;

  for Buddy in FClient.Roster do
    if Buddy.MaySendText then begin
      SyncDestroy(Buddy); // must be sent before any newer messages
      if OfflineSend(Buddy) > 0 then begin
        Chat := FindChat(Buddy);
        if Assigned(Chat) then Chat.DelayedSent;
      end;
    end
    else
      ConnectionLost(Buddy);

  if (FList.Hot >= 0) and not FHover.Shown then begin
    Inc(FHoverTicks);
    if FHoverTicks = 3 then ShowHover;
  end;

  // Windows might have been switched to dark or light
  Inc(FThemeTicks);
  if FThemeTicks >= 6 then begin
    FThemeTicks := 0;
    if SelectTheme(FClient.Config.GetString('Theme')) then ApplyThemeToAllForms;
  end;
end;

{ ---- buddy list ---- }

function TFMain.SelectedBuddy: IBuddy;
begin
  Result := FClient.Roster.ByID(FMenuID);
end;

function CompareBuddies(L: TStringList; A, B: Integer): Integer;
begin
  Result := CompareText(L.Names[A], L.Names[B]);
end;

procedure TFMain.RefreshList;
const
  Order: array[TTorchatStatus] of Char = ('4', '3', '0', '1', '2');
var
  Sorted, IDs: TStringList;
  Buddy: IBuddy;
  I: Integer;
begin
  if not Assigned(FClient) or not Assigned(FList) then exit;
  Sorted := TStringList.Create;
  IDs := TStringList.Create;
  try
    for Buddy in FClient.Roster do
      Sorted.Add(Order[Buddy.Status]
        + StringReplace(AnsiLowerCase(BuddyName(Buddy)), '=', '-', [rfReplaceAll])
        + '=' + Buddy.ID);
    Sorted.CustomSort(@CompareBuddies);
    for I := 0 to Sorted.Count - 1 do
      IDs.Add(Sorted.ValueFromIndex[I]);
    FList.SetBuddies(IDs);
  finally
    Sorted.Free;
    IDs.Free;
  end;
  FMe.Invalidate;
  FWelcome.Invalidate;
end;

procedure TFMain.DoBuddyInfo(ABuddy: IBuddy; out AText: String; out AUnread: Integer);
var
  Chat: TChatPanel;
begin
  AText := '';
  AUnread := 0;
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then begin
    AUnread := Chat.Unread;
    AText := Copy(Chat.LastText, 1, 200);
  end;
  if AText = '' then AText := Copy(ABuddy.ProfileText, 1, 200);
  if AText = '' then AText := StatusText(ABuddy.Status);
  AText := LineBreaksAnyToSpace(AText);
end;

procedure TFMain.DoBuddyMenu(ABuddy: IBuddy);
begin
  FHover.Dismiss;
  FHoverTicks := 100;
  ShowMenuAt(Mouse.CursorPos, ABuddy);
end;

procedure TFMain.DoHot(Sender: TObject);
begin
  FHoverTicks := 0;
  if Assigned(FHover) then FHover.Dismiss;
end;

procedure TFMain.DoListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  FMenuID := FList.Selected;
  case Key of
    VK_DELETE: DoDelete(nil);
    VK_INSERT: DoAdd(nil);
    VK_F2: DoEdit(nil);
  end;
end;

procedure TFMain.DoPaintMe(Sender: TObject);
var
  C: TCanvas;
  T: String;
begin
  if not Assigned(FClient) then exit;
  C := FMe.Canvas;
  T := FClient.Config.GetString('ProfileName');
  if T = '' then T := UI_ME;
  DrawAvatar(C, S(16), S(12), S(40), FClient.Config.GetString('Avatar', True),
    FClient.Config.GetString('AvatarAlpha', True), T, FClient.Roster.OwnID);
  C.Font := Font;
  C.Font.Height := -S(14);
  C.Font.Style := [fsBold];
  C.Font.Color := TC(tcText);
  ui.DrawText(C, Rect(S(68), S(12), FBurnAllButton.Left - S(4), S(34)), T, TEXT_LINE);
  C.Font.Height := -S(12);
  C.Font.Style := [];
  C.Font.Color := TC(tcMuted);
  T := StatusText(FClient.Status);
  FillCircle(C, S(72), S(43), S(4), StatusColor(FClient.Status));
  ui.DrawText(C, Rect(S(82), S(34), FBurnAllButton.Left - S(4), S(52)), T, TEXT_LINE);
  DrawIcon(C, icDown, Bounds(S(85) + MeasureText(C, T, 1000, DT_SINGLELINE).cx, S(37),
    S(14), S(14)), TC(tcMuted));
end;

procedure TFMain.DoPaintInfo(Sender: TObject);
var
  C: TCanvas;
  Dot: TColor;
begin
  if not Assigned(FClient) then exit;
  C := FInfo.Canvas;
  Dot := TC(tcConnecting);
  if not FClient.ListenOK or (FClient.TorProblem = 'tor.exe') then Dot := TC(tcDanger)
  else if FClient.Status = TORCHAT_OFFLINE then Dot := TC(tcOffline)
  else if FClient.TorReady then Dot := TC(tcOnline);
  FillCircle(C, S(20), FInfo.Height div 2, S(4), Dot);
  C.Font := Font;
  C.Font.Height := -S(12);
  C.Font.Color := TC(tcMuted);
  ui.DrawText(C, Rect(S(32), 0, FInfo.Width - S(8), FInfo.Height), FInfoText, TEXT_LINE);
end;

procedure TFMain.DoWelcomeResize(Sender: TObject);
var
  X, Y: Integer;
begin
  X := (FWelcome.Width - FCopyButton.Width - FWelcomeAdd.Width - S(12)) div 2;
  Y := FWelcome.Height div 2 + S(74);
  FCopyButton.SetBounds(X, Y, FCopyButton.Width, S(38));
  FWelcomeAdd.SetBounds(X + FCopyButton.Width + S(12), Y, FWelcomeAdd.Width, S(38));
  FWelcome.Invalidate;
end;

procedure TFMain.DoPaintWelcome(Sender: TObject);
var
  C: TCanvas;
  Y, M: Integer;
  R: TRect;
  T: String;
begin
  if not Assigned(FClient) then exit;
  C := FWelcome.Canvas;
  M := FWelcome.Width div 2;
  Y := FWelcome.Height div 2 - S(150);
  C.StretchDraw(Bounds(M - S(32), Y, S(64), S(64)), BigAppIcon);
  C.Font := Font;
  C.Font.Height := -S(24);
  C.Font.Style := [fsBold];
  C.Font.Color := TC(tcText);
  ui.DrawText(C, Rect(0, Y + S(74), FWelcome.Width, Y + S(108)), 'TorChat 2.0',
    DT_CENTER or DT_SINGLELINE);
  C.Font.Height := -S(13);
  C.Font.Style := [];
  C.Font.Color := TC(tcMuted);
  ui.DrawText(C, Rect(S(24), Y + S(112), FWelcome.Width - S(24), Y + S(146)),
    UI_WELCOME, TEXT_WRAP or DT_CENTER);
  T := FClient.Roster.OwnID;
  if T = '' then T := UI_STARTING_ID;
  C.Font.Height := -S(11);
  M := Min(S(500), FWelcome.Width - S(32));
  R := Bounds((FWelcome.Width - M) div 2, Y + S(154), M, S(54));
  FillRound(C, R, S(10), TC(tcCard));
  FrameRound(C, R, S(10), TC(tcBorder));
  ui.DrawText(C, Rect(R.Left, R.Top + S(8), R.Right, R.Top + S(24)), UI_YOUR_ID,
    DT_CENTER or DT_SINGLELINE);
  C.Font.Height := -S(12);
  C.Font.Color := TC(tcText);
  ui.DrawText(C, Rect(R.Left + S(8), R.Top + S(26), R.Right - S(8), R.Bottom - S(4)), T,
    DT_CENTER or DT_SINGLELINE or DT_END_ELLIPSIS);
end;

procedure TFMain.ShowHover;
var
  Buddy: IBuddy;
  T: String;
  P: TPoint;
begin
  if FNotify.Shown then exit;
  Buddy := FList.BuddyAt(FList.Hot);
  if not Assigned(Buddy) then exit;
  T := StatusText(Buddy.Status) + LineEnding + Buddy.ID;
  if Buddy.Software <> '' then
    T := T + LineEnding + Format(BPOP_CLIENT_SOFTWARE, [Buddy.Software, Buddy.SoftwareVersion]);
  if Buddy.ProfileName <> '' then
    T := T + LineEnding + DEP_NAME + ': ' + Buddy.ProfileName;
  if Buddy.ProfileText <> '' then
    T := T + LineEnding + Buddy.ProfileText;
  P := Mouse.CursorPos;
  FHover.Popup(Buddy, BuddyName(Buddy), T, P.X + S(16), P.Y + S(16));
end;

{ ---- events from the client ---- }

procedure TFMain.BuddyChanged(ABuddy: IBuddy);
var
  Chat: TChatPanel;
begin
  RefreshList;
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then Chat.UpdateBuddy;
end;

procedure TFMain.BuddyStatusChanged(ABuddy: IBuddy);
begin
  if not ABuddy.MaySendText then ConnectionLost(ABuddy);
  BuddyChanged(ABuddy);
end;

procedure TFMain.BuddyRemoved(ABuddy: IBuddy);
var
  Chat: TChatPanel;
begin
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then CloseChat(Chat);
  RefreshList;
end;

procedure TFMain.MessageReceived(ABuddy: IBuddy; const AText: String);
var
  Chat: TChatPanel;
  Cfg: IClientConfig;
begin
  Cfg := FClient.Config;
  Chat := GetChat(ABuddy);
  Chat.MessageReceived(AText, IsReading(Chat));
  if Chat.Unread > 0 then begin
    if FClassic then begin
      if Cfg.GetInt('NoAutoOpen', 0) = 0 then begin
        ShowWithoutFocus(Chat.Host);
        ShowWindow(Chat.Host.Handle, SW_SHOWNOACTIVATE);
      end;
      if Chat.Host.Visible and (Cfg.GetInt('FlashWindow', 1) = 1) then
        FlashForm(Chat.Host, True);
    end
    else begin
      if Cfg.GetInt('NoAutoOpen', 0) = 0 then ShowWithoutFocus(Self);
      if Visible and (Cfg.GetInt('FlashWindow', 1) = 1) then
        FlashForm(Self, True);
    end;
    if Cfg.GetInt('NotifyPopup', 1) = 1 then
      FNotify.Notify(ABuddy, BuddyName(ABuddy), AText);
  end;
  // when the message arrives while we are already looking at this chat,
  // TChatPanel.MessageReceived -> MarkRead already sends the "seen" receipt
  RefreshList;
end;

procedure TFMain.MessageSeen(ABuddy: IBuddy);
var
  Chat: TChatPanel;
begin
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then Chat.MarkSeen;
end;

procedure TFMain.FileReceived(ABuddy: IBuddy; const AID, AFileName: String;
  AFileSize: Int64; ABlockSize: Integer);
var
  T: IFileTransfer;
  F: TTransferForm;
  Chat: TChatPanel;
begin
  try
    T := TGuiFileTransfer.Create(ABuddy, AFileName, AID, AFileSize, ABlockSize);
  except
    on E: Exception do begin
      WriteLn('E could not start receiving: ', E.Message);
      exit;
    end;
  end;
  FClient.AddFileTransfer(T);
  F := TTransferForm.Create(Application, T);
  ShowWithoutFocus(F);
  ShowWindow(F.Handle, SW_SHOWNOACTIVATE);
  FlashForm(F, True);
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then
    Chat.Notice(Format(CHAT_FILE_IN, [AFileName]));
  if FClient.Config.GetInt('NotifyPopup', 1) = 1 then
    FNotify.Notify(ABuddy, BuddyName(ABuddy),
      Format(POPUP_FILE, [BuddyName(ABuddy), AFileName]));
end;

procedure TFMain.SendFile(ABuddy: IBuddy; const AFileName: String);
var
  T: IFileTransfer;
  F: TTransferForm;
begin
  if not ABuddy.MaySendText then begin
    Tell(D_WARN_BUDDY_OFFLINE_TITLE, D_WARN_BUDDY_OFFLINE_MESSAGE);
    exit;
  end;
  T := TGuiFileTransfer.Create(ABuddy, AFileName);
  if T.FileSize <= 0 then begin
    Tell('TorChat', Format(D_WARN_FILE_EMPTY, [ExtractFileName(AFileName)]));
    exit;
  end;
  FClient.AddFileTransfer(T);
  F := TTransferForm.Create(Application, T);
  F.Show;
end;

procedure TFMain.SendFileDialog(ABuddy: IBuddy);
var
  D: TOpenDialog;
begin
  if not ABuddy.MaySendText then begin
    Tell(D_WARN_BUDDY_OFFLINE_TITLE, D_WARN_BUDDY_OFFLINE_MESSAGE);
    exit;
  end;
  D := TOpenDialog.Create(nil);
  try
    D.Title := Format(DFT_FILE_OPEN_TITLE, [BuddyName(ABuddy)]);
    D.Options := D.Options + [ofFileMustExist, ofDontAddToRecent];
    if D.Execute then SendFile(ABuddy, D.FileName);
  finally
    D.Free;
  end;
end;

{ ---- conversations ---- }

function TFMain.FindChat(ABuddy: IBuddy): TChatPanel;
var
  I: Integer;
begin
  for I := 0 to FChats.Count - 1 do begin
    Result := TChatPanel(FChats[I]);
    if Result.Buddy.ID = ABuddy.ID then exit;
  end;
  Result := nil;
end;

function TFMain.GetChat(ABuddy: IBuddy): TChatPanel;
var
  W: TChatWindow;
begin
  Result := FindChat(ABuddy);
  if Assigned(Result) then exit;
  if FClassic then begin
    W := TChatWindow.Create(Self);
    SetupForm(W, 560, 470);
    W.Constraints.MinWidth := S(360);
    W.Constraints.MinHeight := S(300);
    W.Caption := BuddyName(ABuddy);
    W.OnClose := @W.DoClose;
    W.OnActivate := @W.DoActivate;
    Result := TChatPanel.Create(W, W, ABuddy);
    Result.Host := W;
    Result.Visible := True; // it fills its own window
    W.Panel := Result;
    ApplyTheme(W);
  end
  else
    Result := TChatPanel.Create(Self, Self, ABuddy);
  FChats.Add(Result);
end;

function TFMain.IsReading(AChat: TChatPanel): Boolean;
begin
  if Assigned(AChat.Host) then
    Result := AChat.Host.Visible and (AChat.Host.WindowState <> wsMinimized)
      and AChat.Host.HandleAllocated and (GetForegroundWindow = AChat.Host.Handle)
  else
    Result := (AChat = FCurrent) and Visible and (WindowState <> wsMinimized)
      and HandleAllocated and (GetForegroundWindow = Handle);
end;

procedure TFMain.CloseChat(AChat: TChatPanel);
begin
  if Assigned(AChat.Host) then begin
    FChats.Remove(AChat);
    AChat.ClearAll;
    AChat.Host.Hide;
    Application.ReleaseComponent(AChat.Host); // frees the window and its panel
    exit;
  end;
  if AChat = FCurrent then OpenChat(nil);
  AChat.ClearAll;
  FChats.Remove(AChat);
  // we might have been called from one of its own buttons
  AChat.Visible := False;
  Application.ReleaseComponent(AChat);
end;

procedure TFMain.OpenChat(ABuddy: IBuddy);
var
  Chat: TChatPanel = nil;
begin
  FHover.Dismiss;
  FHoverTicks := 100;
  if FClassic then begin
    if not Assigned(ABuddy) then begin
      if FList.CanFocus then FList.SetFocus;
      exit;
    end;
    Chat := GetChat(ABuddy);
    Chat.Host.Visible := True;
    if Chat.Host.WindowState = wsMinimized then Chat.Host.WindowState := wsNormal;
    Chat.Host.BringToFront;
    SetForegroundWindow(Chat.Host.Handle);
    if IsReading(Chat) then Chat.MarkRead;
    Chat.FocusInput;
    FList.Selected := ABuddy.ID;
    RefreshList;
    exit;
  end;
  if Assigned(ABuddy) then Chat := GetChat(ABuddy);
  if Chat <> FCurrent then begin
    if Assigned(Chat) then Chat.Visible := True;
    FWelcome.Visible := not Assigned(Chat);
    if Assigned(FCurrent) then FCurrent.Visible := False;
    FCurrent := Chat;
  end;
  if Assigned(Chat) then begin
    FList.Selected := ABuddy.ID;
    if IsReading(Chat) then Chat.MarkRead;
    Chat.FocusInput;
  end
  else begin
    FList.Selected := '';
    if FList.CanFocus then FList.SetFocus;
  end;
  RefreshList;
end;

procedure TFMain.OpenChatByID(const AID: String);
var
  Buddy: IBuddy;
begin
  Buddy := FClient.Roster.ByID(AID);
  if not Assigned(Buddy) then exit;
  ShowMain;
  OpenChat(Buddy);
end;

function TFMain.HasUnread: Boolean;
var
  I: Integer;
begin
  for I := 0 to FChats.Count - 1 do
    if TChatPanel(FChats[I]).Unread > 0 then exit(True);
  Result := False;
end;

procedure TFMain.DoDropFiles(Sender: TObject; const FileNames: array of String);
begin
  if not Assigned(FCurrent) then exit;
  if Length(FileNames) = 1 then
    SendFile(FCurrent.Buddy, FileNames[0])
  else
    Tell(D_WARN_FILE_ONLY_ONE_TITLE, D_WARN_FILE_ONLY_ONE_MESSAGE);
end;


procedure TFMain.TellInChat(ABuddy: IBuddy; const AText: String);
begin
  GetChat(ABuddy).Notice(AText);
  RefreshList;
end;

procedure TFMain.DestroyLocal(ABuddy: IBuddy);
var
  Chat: TChatPanel;
begin
  Chat := FindChat(ABuddy);
  if Assigned(Chat) then Chat.ClearAll;
  DestroyFiles(ABuddy);
  if FNotify.BuddyID = ABuddy.ID then FNotify.Dismiss;
end;

procedure TFMain.DestroyChat(ABuddy: IBuddy);
begin
  DestroyLocal(ABuddy);
  TellInChat(ABuddy, SD_DONE_LOCAL);
  SetDestroyPending(ABuddy, True);
  Forget(CMD_DESTROY_CHAT, ABuddy);
  if ABuddy.MaySendText then
    SyncDestroy(ABuddy)
  else
    TellInChat(ABuddy, SD_WAITING);
end;

procedure TFMain.SyncDestroy(ABuddy: IBuddy);
begin
  if DestroyPending(ABuddy) and (FAsked.IndexOf(CMD_DESTROY_CHAT + ABuddy.ID) < 0)
  and ABuddy.SendDestroyChat then
    FAsked.Add(CMD_DESTROY_CHAT + ABuddy.ID);
  if TimerPending(ABuddy) and (FAsked.IndexOf(CMD_CHAT_TIMER + ABuddy.ID) < 0)
  and ABuddy.SendChatTimer(ChatTimer(ABuddy)) then
    FAsked.Add(CMD_CHAT_TIMER + ABuddy.ID);
end;

procedure TFMain.ConnectionLost(ABuddy: IBuddy);
begin
  Forget(CMD_CHAT_TIMER, ABuddy);
  if Forget(CMD_DESTROY_CHAT, ABuddy) and DestroyPending(ABuddy) then
    TellInChat(ABuddy, SD_WAITING);
end;

function TFMain.Forget(const ACommand: String; ABuddy: IBuddy): Boolean;
var
  I: Integer;
begin
  I := FAsked.IndexOf(ACommand + ABuddy.ID);
  Result := I >= 0;
  if Result then FAsked.Delete(I);
end;

function TFMain.MustWait(ABuddy: IBuddy): Boolean;
begin
  Result := DestroyPending(ABuddy) and (FAsked.IndexOf(CMD_DESTROY_CHAT + ABuddy.ID) < 0);
end;

procedure TFMain.AskDestroy(ABuddy: IBuddy);
begin
  if Ask(SD_CONFIRM_TITLE, Format(SD_CONFIRM, [BuddyName(ABuddy)]), SD_CONFIRM_BUTTON, True)
  and (ABuddy in FClient.Roster) then
    DestroyChat(ABuddy);
end;

procedure TFMain.SetTimer(ABuddy: IBuddy; ASeconds: Integer);
begin
  SetChatTimer(ABuddy, ASeconds);
  SetTimerPending(ABuddy, True);
  Forget(CMD_CHAT_TIMER, ABuddy);
  TellInChat(ABuddy, Format(SD_TIMER_SET, [TimerText(ASeconds)]));
  SyncDestroy(ABuddy);
  BuddyChanged(ABuddy);
end;

function TFMain.DestroyRequested(ABuddy: IBuddy): Boolean;
begin
  {$IFDEF TORCHAT2}
  Result := False; exit;
  {$ENDIF}
  Result := FClient.Config.GetInt('AllowRemoteDestroy', 1) = 1;
  if not Result then exit;
  DestroyLocal(ABuddy);
  TellInChat(ABuddy, Format(SD_BY_BUDDY, [BuddyName(ABuddy)]));
end;

function TFMain.TimerRequested(ABuddy: IBuddy; ASeconds: Integer): Boolean;
begin
  {$IFDEF TORCHAT2}
  Result := False; exit;
  {$ENDIF}
  Result := FClient.Config.GetInt('AllowRemoteDestroy', 1) = 1;
  if not Result or (ChatTimer(ABuddy) = ASeconds) then exit;
  SetChatTimer(ABuddy, ASeconds);
  TellInChat(ABuddy, Format(SD_TIMER_SET_BUDDY, [BuddyName(ABuddy), TimerText(ASeconds)]));
  BuddyChanged(ABuddy);
end;

procedure TFMain.DestroyReply(ABuddy: IBuddy; const ACommand: String;
  AResult: TDestroyResult);
begin
  if Forget(ACommand, ABuddy) then begin
    if ACommand = CMD_DESTROY_CHAT then SetDestroyPending(ABuddy, False);
    if ACommand = CMD_CHAT_TIMER then SetTimerPending(ABuddy, False);
  end
  else
    exit; // we have not asked for anything
  if ACommand = CMD_DESTROY_CHAT then
    case AResult of
      drAccepted: TellInChat(ABuddy, SD_DONE_REMOTE);
      drRefused: TellInChat(ABuddy, SD_REFUSED);
      drUnsupported: TellInChat(ABuddy, SD_UNSUPPORTED);
    end
  else if ACommand = CMD_CHAT_TIMER then
    case AResult of
      drRefused: TellInChat(ABuddy, SD_TIMER_REFUSED);
      drUnsupported: TellInChat(ABuddy, SD_TIMER_UNSUPPORTED);
    end;
end;

procedure TFMain.DoDestroy(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if Assigned(Buddy) then AskDestroy(Buddy);
end;

procedure TFMain.DoDestroyAll(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
begin
  if not Ask(SD_CONFIRM_TITLE, SD_CONFIRM_ALL, SD_CONFIRM_BUTTON, True) then exit;
  for Buddy in FClient.Roster do begin
    Chat := FindChat(Buddy);
    if Assigned(Chat) or LogExists(Buddy) or (OfflineCount(Buddy) > 0) then
      DestroyChat(Buddy);
  end;
end;

procedure TFMain.DoPanicMenu(Sender: TObject);
begin
  if Ask(DSET_SEC_TITLE, DSET_SEC_WIPE_Q, DSET_SEC_WIPE, True) then
    DoPanicWipe;
end;

procedure TFMain.DoPanicWipe;
begin
  // the actual erase happens after Tor is stopped, in the program's exit path
  PanicRequested := True;
  FQuitting := True;
  Hide;
  Application.Terminate;
end;

{ ---- status, tray ---- }

procedure TFMain.UpdateInfo;
var
  T: String;
begin
  if FInfoTicks > 0 then
    T := FInfoOverride
  else if not FClient.ListenOK then
    T := Format(D_WARN_USED_PORT_MESSAGE, [FClient.Config.ListenInterface, IntToStr(FClient.ListenPort)])
  else if FClient.Status = TORCHAT_OFFLINE then
    T := TOR_OFFLINE
  else if FClient.TorReady then
    T := TOR_READY
  else if FClient.TorProblem = 'tor.exe' then
    T := TOR_MISSING
  else
    T := Format(TOR_STARTING, [FClient.TorProgress]);
  if FInfoText <> T then begin
    FInfoText := T;
    FInfo.Invalidate;
  end;
  if FClient.ListenOK then T := '';
  if FClient.ListenOK and not FClient.TorReady then T := FClient.TorProblem;
  FInfo.Hint := T;
  FInfo.ShowHint := T <> '';
end;

procedure TFMain.UpdateTray;
var
  N: Integer;
begin
  if HasUnread and FBlink then
    N := 5
  else if FClient.TorReady or (FClient.Status = TORCHAT_OFFLINE) then
    N := Ord(FClient.Status)
  else
    N := Ord(TORCHAT_CONNECTING);
  if N = FTrayState then exit;
  FTrayState := N;
  if N = 5 then
    FTray.Icon.Assign(EventIcon)
  else
    FTray.Icon.Assign(StatusIcon(TTorchatStatus(N)));
end;

procedure TFMain.SetOwnStatus(AStatus: TTorchatStatus);
begin
  FClient.SetStatus(AStatus);
  UpdateInfo;
  UpdateTray;
  RefreshList;
end;

procedure TFMain.DoTrayStatus(Sender: TObject);
begin
  SetOwnStatus(TTorchatStatus((Sender as TMenuItem).Tag));
end;

procedure TFMain.ShowMain;
begin
  if WindowState = wsMinimized then WindowState := wsNormal;
  Show;
  BringToFront;
  SetForegroundWindow(Handle);
end;

procedure TFMain.ToggleVisible;
begin
  if Visible and (WindowState <> wsMinimized) then Hide else ShowMain;
end;

procedure TFMain.DoTrayClick(Sender: TObject);
var
  I: Integer;
begin
  // open the unread message, if there is one
  for I := 0 to FChats.Count - 1 do
    if TChatPanel(FChats[I]).Unread > 0 then begin
      OpenChatByID(TChatPanel(FChats[I]).Buddy.ID);
      exit;
    end;
  ToggleVisible;
end;

procedure TFMain.DoCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := FQuitting;
  if not FQuitting then Hide; // continue running in the tray
end;

procedure TFMain.DoQuit(Sender: TObject);
begin
  if HasUnread and not Ask(D_WARN_UNREAD_TITLE, D_WARN_UNREAD_MESSAGE, MTB_QUIT, True) then exit;
  FQuitting := True;
  Hide;
  Application.Terminate;
end;

{ ---- menus ---- }

procedure TFMain.BuildMenu(AMenu: TPopupMenu; ABuddy: IBuddy);
begin
  AMenu.Items.Clear;
  if Assigned(ABuddy) then begin
    AddItem(AMenu, MPOP_CHAT, @DoChat);
    AddItem(AMenu, MPOP_SEND_FILE, @DoSendFile, ABuddy.MaySendText);
    AddItem(AMenu, MPOP_EDIT_CONTACT, @DoEdit);
    AddItem(AMenu, MPOP_DELETE_CONTACT, @DoDelete);
    AddItem(AMenu, '-', nil);
    AddItem(AMenu, MPOP_SHOW_OFFLINE_MESSAGES, @DoShowOffline);
    AddItem(AMenu, MPOP_CLEAR_OFFLINE_MESSAGES, @DoClearOffline, OfflineCount(ABuddy) > 0);
    AddItem(AMenu, '-', nil);
    if LogIsActive(ABuddy) then begin
      AddItem(AMenu, MPOP_STOP_LOG, @DoLogStop);
      AddItem(AMenu, MPOP_DELETE_AND_STOP_LOG, @DoLogDelete);
    end
    else begin
      AddItem(AMenu, MPOP_ACTIVATE_LOG, @DoLogStart);
      if LogExists(ABuddy) then
        AddItem(AMenu, MPOP_DELETE_EXISTING_LOG, @DoLogDelete);
    end;
    {$IFNDEF TORCHAT2}
    AddItem(AMenu, '-', nil);
    AddItem(AMenu, SD_CONTACT_MENU, @DoDestroy);
    {$ENDIF}
    exit;
  end;
  AddItem(AMenu, MPOP_ADD_CONTACT, @DoAdd);
  AddItem(AMenu, MPOP_COPY_ID, @DoCopyID, FClient.Roster.OwnID <> '');
  AddItem(AMenu, MPOP_EDIT_MY_PROFILE, @DoProfile);
  AddItem(AMenu, MPOP_SETTINGS, @DoSettings);
  AddItem(AMenu, MPOP_ABOUT, @DoAbout);
  {$IFNDEF TORCHAT2}
  AddItem(AMenu, '-', nil);
  AddItem(AMenu, SD_ALL_MENU, @DoDestroyAll);
  AddItem(AMenu, DSET_SEC_WIPE, @DoPanicMenu);
  {$ENDIF}
  AddItem(AMenu, '-', nil);
  AddItem(AMenu, MTB_QUIT, @DoQuit);
end;

procedure TFMain.BuildTrayMenu(Sender: TObject);
begin
  FTrayMenu.Items.Clear;
  AddItem(FTrayMenu, MTB_SHOW_HIDE_TORCHAT, @DoTrayClick);
  AddItem(FTrayMenu, '-', nil);
  AddStatusItems(FTrayMenu);
  AddItem(FTrayMenu, '-', nil);
  AddItem(FTrayMenu, MTB_QUIT, @DoQuit);
end;

procedure TFMain.AddStatusItems(AMenu: TPopupMenu);
var
  St: TTorchatStatus;
begin
  for St in [TORCHAT_AVAILABLE, TORCHAT_AWAY, TORCHAT_XA] do
    AddItem(AMenu, StatusText(St), @DoTrayStatus, True, Ord(St), FClient.Status = St);
  AddItem(AMenu, ST_OFFLINE, @DoTrayStatus, True, Ord(TORCHAT_OFFLINE),
    FClient.Status = TORCHAT_OFFLINE);
end;

procedure TFMain.DoMeClick(Sender: TObject);
var
  P: TPoint;
begin
  FStatusMenu.Items.Clear;
  AddStatusItems(FStatusMenu);
  AddItem(FStatusMenu, '-', nil);
  AddItem(FStatusMenu, MPOP_EDIT_MY_PROFILE, @DoProfile);
  P := FMe.ClientToScreen(Classes.Point(S(16), FMe.Height));
  FStatusMenu.PopUp(P.X, P.Y);
end;

procedure TFMain.ShowMenuAt(P: TPoint; ABuddy: IBuddy);
begin
  FMenuID := '';
  if Assigned(ABuddy) then FMenuID := ABuddy.ID;
  BuildMenu(FMenu, ABuddy);
  FMenu.PopUp(P.X, P.Y);
end;

procedure TFMain.ShowMenuBelow(AControl: TControl; ABuddy: IBuddy);
begin
  ShowMenuAt(AControl.ClientToScreen(Classes.Point(0, AControl.Height + S(4))), ABuddy);
end;

procedure TFMain.DoMenuButton(Sender: TObject);
begin
  ShowMenuBelow(FMenuButton, nil);
end;

procedure TFMain.DoChat(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if Assigned(Buddy) then OpenChat(Buddy);
end;

procedure TFMain.DoSendFile(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if Assigned(Buddy) then SendFileDialog(Buddy);
end;

procedure TFMain.DoEdit(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if Assigned(Buddy) then ShowContactDialog(FClient, Buddy);
end;

procedure TFMain.DoDelete(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
begin
  Buddy := SelectedBuddy;
  if not Assigned(Buddy) then exit;
  if not Ask(D_CONFIRM_DELETE_TITLE, Format(D_CONFIRM_DELETE_MESSAGE,
    [BuddyName(Buddy), Buddy.ID]), BTN_YES, True) then exit;
  // might have been removed from the other side in the meantime
  if not (Buddy in FClient.Roster) then exit;
  Chat := FindChat(Buddy);
  if Assigned(Chat) then CloseChat(Chat);
  Buddy.RemoveYourself;
  ForgetBuddy(Buddy);
  RefreshList;
end;

procedure TFMain.DoShowOffline(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if not Assigned(Buddy) then exit;
  if OfflineCount(Buddy) = 0 then
    Tell(MSG_OFFLINE_TITLE, Format(MSG_OFFLINE_EMPTY, [BuddyName(Buddy)]))
  else
    Tell(MSG_OFFLINE_TITLE, Format(MSG_OFFLINE_QUEUED, [BuddyName(Buddy),
      OfflineText(Buddy)]));
end;

procedure TFMain.DoClearOffline(Sender: TObject);
var
  Buddy: IBuddy;
begin
  Buddy := SelectedBuddy;
  if Assigned(Buddy) then OfflineClear(Buddy);
end;

procedure TFMain.DoLogStart(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
begin
  Buddy := SelectedBuddy;
  if not Assigned(Buddy) then exit;
  LogActivate(Buddy, True);
  Chat := FindChat(Buddy);
  if Assigned(Chat) then
    Chat.Notice(Format(LOG_IS_ACTIVATED, [LogFileName(Buddy)]));
end;

procedure TFMain.DoLogStop(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
begin
  Buddy := SelectedBuddy;
  if not Assigned(Buddy) then exit;
  LogActivate(Buddy, False);
  Chat := FindChat(Buddy);
  if Assigned(Chat) then Chat.Notice(LOG_STOPPED);
end;

procedure TFMain.DoLogDelete(Sender: TObject);
var
  Buddy: IBuddy;
  Chat: TChatPanel;
begin
  Buddy := SelectedBuddy;
  if not Assigned(Buddy) then exit;
  LogActivate(Buddy, False);
  LogDelete(Buddy);
  Chat := FindChat(Buddy);
  if Assigned(Chat) then Chat.Notice(LOG_DELETED);
end;

procedure TFMain.DoAdd(Sender: TObject);
begin
  ShowContactDialog(FClient, nil);
  RefreshList;
end;

procedure TFMain.DoCopyID(Sender: TObject);
begin
  if FClient.Roster.OwnID = '' then exit;
  Clipboard.AsText := FClient.Roster.OwnID;
  FInfoOverride := ID_COPIED;
  FInfoTicks := 8;
  UpdateInfo;
end;

procedure TFMain.DoProfile(Sender: TObject);
begin
  ShowProfileDialog(FClient);
  RefreshList;
end;

procedure TFMain.DoSettings(Sender: TObject);
begin
  ShowSettingsDialog(FClient);
end;

procedure TFMain.DoAbout(Sender: TObject);
begin
  ShowAboutDialog;
end;

end.
