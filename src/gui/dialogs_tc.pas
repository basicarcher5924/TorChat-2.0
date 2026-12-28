{ TorChat - contact, profile, settings and about dialogs.
  License: GPL version 3 or later }
unit dialogs_tc;

{$mode objfpc}{$H+}

interface

uses
  LCLType, Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Menus,
  Dialogs, tc_interface, client_object, ui;

{ ABuddy = nil: add a new one }
procedure ShowContactDialog(AClient: TGuiClient; ABuddy: IBuddy);
procedure ShowProfileDialog(AClient: TGuiClient);
procedure ShowSettingsDialog(AClient: TGuiClient);
procedure ShowAboutDialog;
function UnlockProfileDialog(const DataDir: String): Boolean;
procedure Tell(const ATitle, AText: String);
function Ask(const ATitle, AText, AYes: String; ADanger: Boolean = False): Boolean;

type
  TMethodProc = procedure of object;
var
  PanicHandler: TMethodProc = nil;

implementation

uses
  gui_util, language, tc_onion, tc_const, history, tc_crypto, tc_vault;

type
  { TBaseDialog }
  TBaseDialog = class(TUIForm)
  strict private
    FOk: TNotifyEvent;
    procedure DoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    Client: TGuiClient;
    constructor Create(const ACaption: String; W, H: Integer); reintroduce;
    procedure AddOkCancel(AOk: TNotifyEvent);
    procedure Accept(Sender: TObject);
    function AddEdit(AParent: TWinControl; const AText: String; X, Y, W: Integer): TEdit;
    function AddMemo(X, Y, W, H: Integer): TMemo;
    function AddCheck(AParent: TWinControl; const AText, AKey: String; ADefault, Y: Integer): TUICheck;
    function Run: Integer;
  end;

  { TContactDialog }
  TContactDialog = class(TBaseDialog)
  public
    Buddy: IBuddy;
    EID, EName: TEdit;
    MIntro: TMemo;
    procedure DoOk(Sender: TObject);
  end;

  { TProfileDialog }
  TProfileDialog = class(TBaseDialog)
  public
    EName: TEdit;
    MText: TMemo;
    Img: TPaintBox;
    RGB, Alpha: String;
    AvatarChanged: Boolean;
    procedure DoPaintAvatar(Sender: TObject);
    procedure DoSet(Sender: TObject);
    procedure DoRemove(Sender: TObject);
    procedure DoOk(Sender: TObject);
  end;

  { TSettingsDialog }
  TSettingsDialog = class(TBaseDialog)
  public
    RBuiltin, RExternal: TUICheck;
    ESocks, EListen, EHost, EExtSocks, EOwn, EIface, ETemp: TEdit;
    BLang, BTheme: TUIButton;
    LangIndex, ThemeIndex: Integer;
    CHidden, CNoOpen, CPopup, CFlash, CTemp, CAllowDestroy, CClassic, CNoTrace: TUICheck;
    BPass: TUIButton;
    LPassStatus: TLabel;
    Tabs: array[0..3] of TUIButton;
    Pages: array[0..3] of TUIPanel;
    Choices: TPopupMenu;
    procedure DoOk(Sender: TObject);
    procedure DoMode(Sender: TObject);
    procedure DoPass(Sender: TObject);
    procedure DoWipe(Sender: TObject);
    procedure UpdatePassUI;
    procedure DoTab(Sender: TObject);
    procedure DoChoose(Sender: TObject);
    procedure DoChosenLang(Sender: TObject);
    procedure DoChosenTheme(Sender: TObject);
  end;

{ TBaseDialog }

constructor TBaseDialog.Create(const ACaption: String; W, H: Integer);
begin
  inherited CreateNew(Application);
  SetupForm(Self, W, H);
  BorderStyle := bsDialog;
  Caption := ACaption;
  KeyPreview := True;
  OnKeyDown := @DoKey;
end;

procedure TBaseDialog.DoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then begin
    Key := 0;
    ModalResult := mrCancel;
  end
  else if (Key = VK_RETURN) and Assigned(FOk) and not (ActiveControl is TCustomMemo)
  and not (ActiveControl is TUIButton) then begin
    Key := 0;
    FOk(nil);
  end;
end;

function TBaseDialog.Run: Integer;
begin
  ApplyTheme(Self);
  Result := ShowModal;
end;

procedure TBaseDialog.Accept(Sender: TObject);
begin
  ModalResult := mrOk;
end;

procedure TBaseDialog.AddOkCancel(AOk: TNotifyEvent);
var
  W, H: Integer;
begin
  FOk := AOk;
  W := ClientWidth * 96 div Screen.PixelsPerInch;
  H := ClientHeight * 96 div Screen.PixelsPerInch;
  AddButton(Self, BTN_OK, W - 232, H - 50, 104, bkPrimary).OnClick := AOk;
  AddButton(Self, BTN_CANCEL, W - 120, H - 50, 104).ModalResult := mrCancel;
end;

function TBaseDialog.AddEdit(AParent: TWinControl; const AText: String; X, Y, W: Integer): TEdit;
var
  F: TUIField;
begin
  F := TUIField.Create(Self);
  F.Parent := AParent;
  F.SetBounds(S(X), S(Y), S(W), S(32));
  Result := TEdit.Create(Self);
  F.Attach(Result, False);
  Result.Text := AText;
end;

function TBaseDialog.AddMemo(X, Y, W, H: Integer): TMemo;
var
  F: TUIField;
begin
  F := TUIField.Create(Self);
  F.Parent := Self;
  F.SetBounds(S(X), S(Y), S(W), S(H));
  Result := TMemo.Create(Self);
  F.Attach(Result, True);
end;

function TBaseDialog.AddCheck(AParent: TWinControl; const AText, AKey: String;
  ADefault, Y: Integer): TUICheck;
begin
  Result := TUICheck.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(S(4), S(Y), S(470), S(34));
  Result.Caption := AText;
  Result.Checked := Client.Config.GetInt(AKey, ADefault) = 1;
end;

{ message boxes }

type
  TMessageText = class(TUIPanel)
  protected
    procedure Paint; override;
  end;

procedure TMessageText.Paint;
begin
  inherited Paint;
  Canvas.Font := Font;
  Canvas.Font.Color := TC(tcText);
  ui.DrawText(Canvas, ClientRect, Caption, TEXT_WRAP);
end;

function MessageBox(const ATitle, AText, AYes, ANo: String; ADanger: Boolean): Boolean;
var
  D: TBaseDialog;
  T: TMessageText;
  H: Integer;
  K: TUIButtonKind = bkPrimary;
begin
  D := TBaseDialog.Create(ATitle, 430, 160);
  try
    D.HandleNeeded;
    D.Canvas.Font := D.Font;
    H := MeasureText(D.Canvas, AText, S(390), TEXT_WRAP).cy + S(8);
    T := TMessageText.Create(D);
    T.Parent := D;
    T.Back := tcWindow;
    T.Caption := AText;
    T.SetBounds(S(20), S(20), S(390), H);
    D.ClientHeight := S(20) + H + S(66);
    if ADanger then K := bkDanger;
    with AddButton(D, AYes, 430 - 124, 0, 104, K) do begin
      ModalResult := mrOk;
      Top := D.ClientHeight - S(50);
      if ANo <> '' then Left := Left - S(112);
      if not ADanger then D.ActiveControl := TWinControl(D.Controls[D.ControlCount - 1]);
    end;
    if ANo <> '' then
      with AddButton(D, ANo, 430 - 124, 0, 104) do begin
        ModalResult := mrCancel;
        Top := D.ClientHeight - S(50);
        // pressing Enter by accident must not destroy anything
        if ADanger then D.ActiveControl := TWinControl(D.Controls[D.ControlCount - 1]);
      end;
    Result := D.Run = mrOk;
  finally
    D.Free;
  end;
end;

procedure Tell(const ATitle, AText: String);
begin
  MessageBox(ATitle, AText, BTN_OK, '', False);
end;

function Ask(const ATitle, AText, AYes: String; ADanger: Boolean): Boolean;
begin
  Result := MessageBox(ATitle, AText, AYes, BTN_CANCEL, ADanger);
end;

{ ---- passphrase prompts ---- }

type
  TPassDialog = class(TBaseDialog)
  public
    E1, E2: TEdit;
    Confirm: Boolean;
    procedure DoOk(Sender: TObject);
  end;

procedure TPassDialog.DoOk(Sender: TObject);
begin
  if Confirm then begin
    if Length(E1.Text) < 8 then begin Tell(Caption, DSET_SEC_PASS_SHORT); exit; end;
    if E1.Text <> E2.Text then begin Tell(Caption, DSET_SEC_PASS_MISMATCH); exit; end;
  end
  else
    if E1.Text = '' then exit;
  ModalResult := mrOk;
end;

function AskPassphrase(const ATitle, APrompt: String; out Pass: String): Boolean;
var
  D: TPassDialog;
begin
  D := TPassDialog.Create(ATitle, 430, 200);
  try
    D.Confirm := False;
    AddLabel(D, APrompt, 20, 18, 390, True);
    D.E1 := D.AddEdit(D, '', 20, 70, 390);
    D.E1.PasswordChar := '*';
    D.AddOkCancel(@D.DoOk);
    D.ActiveControl := D.E1;
    Result := D.Run = mrOk;
    if Result then Pass := D.E1.Text;
  finally
    D.Free;
  end;
end;

function AskNewPassphrase(out Pass: String): Boolean;
var
  D: TPassDialog;
begin
  D := TPassDialog.Create(DSET_SEC_TITLE, 460, 320);
  try
    D.Confirm := True;
    AddLabel(D, DSET_SEC_PASS_WARN, 20, 16, 420, True);
    AddLabel(D, DSET_SEC_PASS_NEW, 20, 92, 420);
    D.E1 := D.AddEdit(D, '', 20, 114, 420);
    D.E1.PasswordChar := '*';
    AddLabel(D, DSET_SEC_PASS_REPEAT, 20, 158, 420);
    D.E2 := D.AddEdit(D, '', 20, 180, 420);
    D.E2.PasswordChar := '*';
    D.AddOkCancel(@D.DoOk);
    D.ActiveControl := D.E1;
    Result := D.Run = mrOk;
    if Result then Pass := D.E1.Text;
  finally
    D.Free;
  end;
end;

function UnlockProfileDialog(const DataDir: String): Boolean;
var
  Pass, Prompt: String;
begin
  Result := False;
  Prompt := DSET_UNLOCK_PROMPT;
  repeat
    if not AskPassphrase(DSET_UNLOCK_TITLE, Prompt, Pass) then exit;
    if VaultUnlock(DataDir, StrToBytes(Pass)) then begin
      VaultPass := StrToBytes(Pass);
      VaultHasPass := True;
      exit(True);
    end;
    Prompt := DSET_UNLOCK_WRONG + ' ' + DSET_UNLOCK_PROMPT;
  until False;
end;

{ TContactDialog }

procedure ShowContactDialog(AClient: TGuiClient; ABuddy: IBuddy);
var
  D: TContactDialog;
  T: String;
begin
  if Assigned(ABuddy) then T := DEC_TITLE_EDIT else T := DEC_TITLE_ADD;
  D := TContactDialog.Create(T, 500, 332);
  try
    D.Client := AClient;
    D.Buddy := ABuddy;
    if Assigned(ABuddy) then D.ClientHeight := S(212);
    AddLabel(D, DEC_TORCHAT_ID, 20, 16, 460, True);
    D.EID := D.AddEdit(D, '', 20, 36, 460);
    AddLabel(D, DEC_DISPLAY_NAME, 20, 82, 460, True);
    D.EName := D.AddEdit(D, '', 20, 102, 460);
    if Assigned(ABuddy) then begin
      D.EID.Text := ABuddy.ID;
      D.EID.ReadOnly := True;
      D.EName.Text := ABuddy.LocalAlias;
      D.ActiveControl := D.EName;
    end
    else begin
      AddLabel(D, DEC_INTRODUCTION, 20, 148, 460, True);
      D.MIntro := D.AddMemo(20, 168, 460, 84);
      T := AClient.Config.GetString('ProfileName');
      if T <> '' then D.MIntro.Text := Format(DEC_INTRO_TEXT, [T]);
      D.ActiveControl := D.EID;
    end;
    D.AddOkCancel(@D.DoOk);
    D.Run;
  finally
    D.Free;
  end;
end;

procedure TContactDialog.DoOk(Sender: TObject);
var
  ID, E: String;
begin
  if Assigned(Buddy) then begin
    Buddy.SetLocalAlias(Trim(EName.Text));
    ModalResult := mrOk;
    exit;
  end;
  ID := NormalizeOnionName(EID.Text);
  E := '';
  if Length(ID) <> ONION_LENGTH then E := Format(DEC_MSG_LENGTH, [Length(ID)])
  else if not OnionCharsOK(ID) then E := DEC_MSG_ONLY_ALPANUM
  else if not IsValidOnionName(ID) then E := DEC_MSG_CHECKSUM
  else if Assigned(Client.Roster.ByID(ID)) then E := Format(DEC_MSG_ALREADY_ON_LIST, [ID]);
  if E <> '' then begin
    Tell(Caption, E);
    exit;
  end;
  Buddy := Client.UserAddBuddy(ID, Trim(EName.Text));
  // will be sent as soon as the connection is established
  if Assigned(Buddy) and (Trim(MIntro.Text) <> '') then
    OfflineAdd(Buddy, Trim(MIntro.Text));
  ModalResult := mrOk;
end;

{ TProfileDialog }

procedure ShowProfileDialog(AClient: TGuiClient);
var
  D: TProfileDialog;
begin
  D := TProfileDialog.Create(DEP_TITLE, 500, 340);
  try
    D.Client := AClient;
    AddLabel(D, DEC_TORCHAT_ID, 20, 16, 460, True);
    D.AddEdit(D, AClient.Roster.OwnID, 20, 36, 460).ReadOnly := True;
    AddLabel(D, DEP_NAME, 20, 82, 280, True);
    D.EName := D.AddEdit(D, AClient.Config.GetString('ProfileName'), 20, 102, 280);
    AddLabel(D, DEP_TEXT, 20, 148, 280, True);
    D.MText := D.AddMemo(20, 168, 280, 96);
    D.MText.Text := AClient.Config.GetString('ProfileText');
    D.Img := TPaintBox.Create(D);
    D.Img.Parent := D;
    D.Img.SetBounds(S(360), S(90), S(80), S(80));
    D.Img.OnPaint := @D.DoPaintAvatar;
    AddButton(D, DEP_SET_AVATAR, 324, 186, 156).OnClick := @D.DoSet;
    AddButton(D, DEP_REMOVE_AVATAR, 324, 228, 156).OnClick := @D.DoRemove;
    D.RGB := AClient.Config.GetString('Avatar', True);
    D.Alpha := AClient.Config.GetString('AvatarAlpha', True);
    D.AddOkCancel(@D.DoOk);
    D.ActiveControl := D.EName;
    D.Run;
  finally
    D.Free;
  end;
end;

procedure TProfileDialog.DoPaintAvatar(Sender: TObject);
begin
  DrawAvatar(Img.Canvas, 0, 0, Img.Width, RGB, Alpha, EName.Text, Client.Roster.OwnID);
end;

procedure TProfileDialog.DoSet(Sender: TObject);
var
  O: TOpenDialog;
  R, A: String;
begin
  O := TOpenDialog.Create(nil);
  try
    O.Title := DEP_AVATAR_SELECT_PNG;
    O.Filter := DEP_PNG_FILES + '|*.png;*.jpg;*.jpeg;*.gif;*.bmp|' + DEP_ALL_FILES + '|*.*';
    O.Options := O.Options + [ofFileMustExist, ofDontAddToRecent];
    if not O.Execute then exit;
    try
      LoadAvatarFile(O.FileName, R, A);
    except
      on E: Exception do begin
        Tell(DEP_WARN_TITLE, E.Message);
        exit;
      end;
    end;
    RGB := R;
    Alpha := A;
    AvatarChanged := True;
    Img.Invalidate;
  finally
    O.Free;
  end;
end;

procedure TProfileDialog.DoRemove(Sender: TObject);
begin
  RGB := '';
  Alpha := '';
  AvatarChanged := True;
  Img.Invalidate;
end;

procedure TProfileDialog.DoOk(Sender: TObject);
begin
  Client.SetOwnProfile(Trim(EName.Text), Trim(MText.Text));
  if AvatarChanged then Client.SetOwnAvatarData(RGB, Alpha);
  ModalResult := mrOk;
end;

{ TSettingsDialog }

const
  Langs: array[0..2] of String = ('', 'en', 'es');
  Themes: array[0..2] of String = ('', 'light', 'dark');

function LangName(I: Integer): String;
begin
  case I of
    1: Result := 'English';
    2: Result := 'Español';
  else
    Result := DSET_GUI_LANGUAGE_AUTO;
  end;
end;

function ThemeName(I: Integer): String;
begin
  case I of
    1: Result := DSET_GUI_THEME_LIGHT;
    2: Result := DSET_GUI_THEME_DARK;
  else
    Result := DSET_GUI_THEME_AUTO;
  end;
end;

procedure ShowSettingsDialog(AClient: TGuiClient);
var
  D: TSettingsDialog;
  P: TWinControl;
  I, X: Integer;

  function Field(const ALabel, AValue: String; X, Y: Integer): TEdit;
  begin
    AddLabel(P, ALabel, X, Y + 8, 170, True);
    Result := D.AddEdit(P, AValue, X + 176, Y, 270);
  end;

  function Radio(const ACaption: String; Y: Integer): TUICheck;
  begin
    Result := TUICheck.Create(D);
    Result.Parent := P;
    Result.Radio := True;
    Result.SetBounds(S(4), S(Y), S(470), S(34));
    Result.Caption := ACaption;
  end;

  function Choice(const ALabel: String; Y: Integer): TUIButton;
  begin
    AddLabel(P, ALabel, 4, Y + 8, 170, True);
    Result := AddButton(P, '', 180, Y, 200);
    Result.Icon := icDown;
    Result.LeftAlign := True;
    Result.OnClick := @D.DoChoose;
  end;

begin
  D := TSettingsDialog.Create(DSET_TITLE, 560, 480);
  try
    D.Client := AClient;
    D.Choices := TPopupMenu.Create(D);
    X := S(20);
    for I := 0 to 3 do begin
      D.Tabs[I] := AddButton(D, '', 0, 14, 100, bkGhost);
      case I of
        0: D.Tabs[I].Caption := DSET_NET_TITLE;
        1: D.Tabs[I].Caption := DSET_GUI_TITLE;
        2: D.Tabs[I].Caption := DSET_MISC_TITLE;
        3: D.Tabs[I].Caption := DSET_SEC_TITLE;
      end;
      D.Tabs[I].Font := D.Font;
      D.Tabs[I].Width := D.Tabs[I].IdealWidth;
      D.Tabs[I].Left := X;
      D.Tabs[I].Tag := I;
      D.Tabs[I].OnClick := @D.DoTab;
      Inc(X, D.Tabs[I].Width + S(6));
      D.Pages[I] := TUIPanel.Create(D);
      D.Pages[I].Parent := D;
      D.Pages[I].SetBounds(S(20), S(62), S(520), S(330));
    end;
    with AClient.Config do begin
      P := D.Pages[0];
      D.RBuiltin := Radio(DSET_NET_BUILTIN, 0);
      D.ESocks := Field(DSET_NET_TOR_SOCKS, GetString('TorPort'), 28, 38);
      D.ESocks.TextHint := '11109';
      D.RExternal := Radio(DSET_NET_EXTERNAL, 82);
      D.EHost := Field(DSET_NET_TOR_ADDRESS, GetString('TorHost'), 28, 122);
      D.EHost.TextHint := '127.0.0.1';
      D.EExtSocks := Field(DSET_NET_TOR_SOCKS, GetString('ExternalTorPort'), 28, 160);
      D.EExtSocks.TextHint := '9050';
      D.EOwn := Field(DSET_NET_OWN_HOSTNAME, GetString('ExternalOwnID'), 28, 198);
      D.EIface := Field(DSET_NET_LISTEN_INTERFACE, GetString('ListenInterface'), 28, 236);
      D.EIface.TextHint := '127.0.0.1';
      D.EListen := Field(DSET_NET_LISTEN_PORT, GetString('ListenPort'), 28, 290);
      D.EListen.TextHint := '11009';
      D.RExternal.Checked := GetInt('ExternalTor', 0) = 1;
      D.RBuiltin.Checked := not D.RExternal.Checked;
      D.RExternal.OnChange := @D.DoMode;
      D.DoMode(nil);

      P := D.Pages[1];
      D.BLang := Choice(DSET_GUI_LANGUAGE, 0);
      D.BTheme := Choice(DSET_GUI_THEME, 42);
      for I := 0 to 2 do begin
        if GetString('Language') = Langs[I] then D.LangIndex := I;
        if GetString('Theme') = Themes[I] then D.ThemeIndex := I;
      end;
      D.BLang.Caption := LangName(D.LangIndex);
      D.BTheme.Caption := ThemeName(D.ThemeIndex);
      D.CHidden := D.AddCheck(P, DSET_GUI_OPEN_MAIN_HIDDEN, 'StartHidden', 0, 94);
      D.CNoOpen := D.AddCheck(P, DSET_GUI_OPEN_CHAT_HIDDEN, 'NoAutoOpen', 0, 132);
      D.CPopup := D.AddCheck(P, DSET_GUI_NOTIFICATION_POPUP, 'NotifyPopup', 1, 170);
      D.CFlash := D.AddCheck(P, DSET_GUI_FLASH_WINDOW, 'FlashWindow', 1, 208);
      {$IFNDEF TORCHAT2}
      D.CClassic := D.AddCheck(P, DSET_GUI_CLASSIC_MODE, 'GuiClassic', 0, 246);
      {$ENDIF}

      P := D.Pages[2];
      D.CAllowDestroy := D.AddCheck(P, SD_ALLOW, 'AllowRemoteDestroy', 1, 0);
      D.CTemp := D.AddCheck(P, DSET_MISC_TEMP_IN_DATA, 'TempInDataDir', 1, 46);
      AddLabel(P, DSET_MISC_TEMP_CUSTOM_DIR, 4, 96, 470, True);
      D.ETemp := D.AddEdit(P, GetString('TempDir'), 4, 118, 470);

      P := D.Pages[3];
      D.CNoTrace := D.AddCheck(P, DSET_SEC_NOTRACE, 'NoTrace', 0, 0);
      AddLabel(P, DSET_SEC_NOTRACE_HINT, 4, 30, 500, True).Height := S(34);
      AddLabel(P, DSET_SEC_PASS_INTRO, 4, 74, 500, True).Height := S(52);
      D.LPassStatus := AddLabel(P, '', 4, 134, 500, True);
      D.BPass := AddButton(P, '', 4, 160, 280, bkSecondary);
      D.BPass.OnClick := @D.DoPass;
      D.UpdatePassUI;
      {$IFNDEF TORCHAT2}
      AddLabel(P, DSET_SEC_WIPE_INTRO, 4, 212, 500, True).Height := S(34);
      AddButton(P, DSET_SEC_WIPE, 4, 262, 320, bkDanger).OnClick := @D.DoWipe;
      {$ENDIF}
    end;
    AddLabel(D, DSET_RESTART, 20, 404, 470, True);
    D.AddOkCancel(@D.DoOk);
    D.DoTab(D.Tabs[0]);
    D.Run;
  finally
    D.Free;
  end;
end;

procedure TSettingsDialog.DoTab(Sender: TObject);
var
  I: Integer;
begin
  for I := 0 to High(Tabs) do begin
    Tabs[I].Selected := Tabs[I] = Sender;
    Pages[I].Visible := Tabs[I].Selected;
    if Showing and Tabs[I].Selected then Tabs[I].SetFocus;
    Tabs[I].Invalidate;
  end;
end;

procedure TSettingsDialog.DoChoose(Sender: TObject);
var
  I: Integer;
  P: TPoint;
begin
  Choices.Items.Clear;
  for I := 0 to 2 do
    if Sender = BLang then
      AddItem(Choices, LangName(I), @DoChosenLang, True, I, I = LangIndex)
    else
      AddItem(Choices, ThemeName(I), @DoChosenTheme, True, I, I = ThemeIndex);
  P := TControl(Sender).ClientToScreen(Point(0, TControl(Sender).Height));
  Choices.PopUp(P.X, P.Y);
end;

procedure TSettingsDialog.DoChosenLang(Sender: TObject);
begin
  LangIndex := TMenuItem(Sender).Tag;
  BLang.Caption := LangName(LangIndex);
end;

procedure TSettingsDialog.DoChosenTheme(Sender: TObject);
begin
  ThemeIndex := TMenuItem(Sender).Tag;
  BTheme.Caption := ThemeName(ThemeIndex);
end;

procedure TSettingsDialog.DoMode(Sender: TObject);
begin
  ESocks.Enabled := RBuiltin.Checked;
  EHost.Enabled := RExternal.Checked;
  EExtSocks.Enabled := RExternal.Checked;
  EOwn.Enabled := RExternal.Checked;
  EIface.Enabled := RExternal.Checked;
end;

procedure TSettingsDialog.UpdatePassUI;
begin
  if VaultHasPass then begin
    LPassStatus.Caption := DSET_SEC_PASS_STATUS_ON;
    BPass.Caption := DSET_SEC_PASS_ON;
  end
  else begin
    LPassStatus.Caption := DSET_SEC_PASS_STATUS_OFF;
    BPass.Caption := DSET_SEC_PASS_OFF;
  end;
  BPass.Invalidate;
end;

procedure TSettingsDialog.DoPass(Sender: TObject);
var
  P: String;
begin
  if VaultHasPass then begin
    if Ask(DSET_SEC_TITLE, DSET_SEC_PASS_REMOVE_Q, BTN_YES) then begin
      VaultHasPass := False;
      WipeBytes(VaultPass);
      Client.Config.SetInt('ProfileEncrypted', 0);
      Client.Config.Save;
      Tell(DSET_SEC_TITLE, DSET_SEC_PASS_REMOVED);
      UpdatePassUI;
    end;
  end
  else begin
    if not CryptoOK then begin
      Tell(DSET_SEC_TITLE, DSET_SEC_PASS_STATUS_OFF);
      exit;
    end;
    if AskNewPassphrase(P) then begin
      VaultPass := StrToBytes(P);
      VaultHasPass := True;
      Client.Config.SetInt('ProfileEncrypted', 1);
      Client.Config.Save;
      Tell(DSET_SEC_TITLE, DSET_SEC_PASS_SET);
      UpdatePassUI;
    end;
  end;
end;

procedure TSettingsDialog.DoWipe(Sender: TObject);
begin
  if Ask(DSET_SEC_TITLE, DSET_SEC_WIPE_Q, DSET_SEC_WIPE, True) then begin
    ModalResult := mrCancel;
    if Assigned(PanicHandler) then PanicHandler;
  end;
end;

procedure TSettingsDialog.DoOk(Sender: TObject);
var
  LangChanged: Boolean;

  function PortOK(E: TEdit): Boolean;
  var
    N: Integer;
  begin
    N := StrToIntDef(Trim(E.Text), -1);
    Result := (Trim(E.Text) = '') or ((N > 0) and (N < 65536));
    if not Result then
      Tell(DSET_TITLE, '"' + E.Text + '" ?');
  end;

begin
  if not (PortOK(ESocks) and PortOK(EListen) and PortOK(EExtSocks)) then exit;
  if RExternal.Checked and not IsValidOnionName(NormalizeOnionName(EOwn.Text)) then begin
    Tell(DSET_TITLE, DSET_NET_OWN_HOSTNAME + ': ' + DEC_MSG_CHECKSUM);
    exit;
  end;
  LangChanged := Langs[LangIndex] <> Client.Config.GetString('Language');
  with Client.Config do begin
    SetInt('ExternalTor', Ord(RExternal.Checked));
    SetString('TorPort', Trim(ESocks.Text));
    SetString('ListenPort', Trim(EListen.Text));
    SetString('TorHost', Trim(EHost.Text));
    SetString('ExternalTorPort', Trim(EExtSocks.Text));
    SetString('ExternalOwnID', Trim(EOwn.Text));
    SetString('ListenInterface', Trim(EIface.Text));
    SetString('Language', Langs[LangIndex]);
    SetString('Theme', Themes[ThemeIndex]);
    SetInt('AllowRemoteDestroy', Ord(CAllowDestroy.Checked));
    SetInt('StartHidden', Ord(CHidden.Checked));
    SetInt('NoAutoOpen', Ord(CNoOpen.Checked));
    SetInt('NotifyPopup', Ord(CPopup.Checked));
    SetInt('FlashWindow', Ord(CFlash.Checked));
    {$IFNDEF TORCHAT2}
    SetInt('GuiClassic', Ord(CClassic.Checked));
    {$ENDIF}
    SetInt('TempInDataDir', Ord(CTemp.Checked));
    SetString('TempDir', Trim(ETemp.Text));
    SetInt('NoTrace', Ord(CNoTrace.Checked));
    Save;
  end;
  if SelectTheme(Themes[ThemeIndex]) then ApplyThemeToAllForms;
  if LangChanged then
    Tell('TorChat 2.0',
      'El idioma se aplicará al reiniciar TorChat 2.0.' + LineEnding +
      'The language will take effect after you restart TorChat 2.0.');
  ModalResult := mrOk;
end;

{ about }

procedure ShowAboutDialog;
var
  D: TBaseDialog;
  I: TImage;
begin
  D := TBaseDialog.Create(ABOUT_TITLE, 500, 372);
  try
    I := TImage.Create(D);
    I.Parent := D;
    I.SetBounds(S(20), S(20), S(48), S(48));
    I.Stretch := True;
    I.Picture.Assign(BigAppIcon);
    with AddLabel(D, 'TorChat ' + SOFTWARE_VERSION, 84, 27, 380) do begin
      Font.Height := -S(22);
      Font.Style := [fsBold];
      Height := S(34);
    end;
    AddLabel(D, ABOUT_TEXT, 20, 86, 460).Height := S(220);
    with AddButton(D, BTN_CLOSE, 376, 322, 104, bkPrimary) do ModalResult := mrOk;
    D.Run;
  finally
    D.Free;
  end;
end;

end.
