{ TorChat - small helpers for the GUI. License: GPL version 3 or later }
unit gui_util;

{$mode objfpc}{$H+}

interface

uses
  Windows, Types, Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, Menus,
  IntfGraphics, FPImage, tc_interface, ui;

function StatusIcon(AStatus: TTorchatStatus): TIcon;
function EventIcon: TIcon;
function AppIcon: TIcon;
function BigAppIcon: TIcon;
function StatusText(AStatus: TTorchatStatus): String;
function StatusColor(AStatus: TTorchatStatus): TColor;
procedure FlashForm(AForm: TCustomForm; AStart: Boolean);
procedure ShowWithoutFocus(AForm: TCustomForm);
procedure SetupForm(AForm: TForm; AWidth, AHeight: Integer);
function AddLabel(AParent: TWinControl; const AText: String; X, Y, W: Integer;
  AMuted: Boolean = False): TLabel;
function AddButton(AParent: TWinControl; const AText: String; X, Y, W: Integer;
  AKind: TUIButtonKind = bkSecondary): TUIButton;
procedure AddItem(AMenu: TPopupMenu; const ACaption: String; AClick: TNotifyEvent;
  AEnabled: Boolean = True; ATag: Integer = 0; AChecked: Boolean = False);
{ may raise an exception if the file can not be read }
procedure LoadAvatarFile(const AFileName: String; out RGB, Alpha: String);

implementation

uses
  language;

var
  Icons: array[0..7] of TIcon;

function GetIcon(I: Integer): TIcon;
const
  Names: array[0..7] of String = ('ICO_OFFLINE', 'ICO_CONNECTING',
    'ICO_ONLINE', 'ICO_AWAY', 'ICO_XA', 'ICO_EVENT', 'MAINICON', 'MAINICON');
var
  Size: Integer;
begin
  if not Assigned(Icons[I]) then begin
    if I = 7 then Size := S(64) else Size := S(16);
    Icons[I] := TIcon.Create;
    Icons[I].LoadFromResourceName(HInstance, Names[I]);
    Icons[I].Current := Icons[I].GetBestIndexForSize(Types.Size(Size, Size));
  end;
  Result := Icons[I];
end;

function StatusIcon(AStatus: TTorchatStatus): TIcon;
begin
  Result := GetIcon(Ord(AStatus));
end;

function EventIcon: TIcon;
begin
  Result := GetIcon(5);
end;

function AppIcon: TIcon;
begin
  Result := GetIcon(6);
end;

function BigAppIcon: TIcon;
begin
  Result := GetIcon(7);
end;

function StatusText(AStatus: TTorchatStatus): String;
begin
  case AStatus of
    TORCHAT_AVAILABLE: Result := ST_AVAILABLE;
    TORCHAT_AWAY: Result := ST_AWAY;
    TORCHAT_XA: Result := ST_EXTENDED_AWAY;
    TORCHAT_CONNECTING: Result := BPOP_CONNECTED_AWAITING_RETURN_CONN;
  else
    Result := ST_OFFLINE;
  end;
end;

function StatusColor(AStatus: TTorchatStatus): TColor;
const
  C: array[TTorchatStatus] of TThemeColor = (tcOffline, tcConnecting, tcOnline, tcAway, tcXA);
begin
  Result := TC(C[AStatus]);
end;

procedure FlashForm(AForm: TCustomForm; AStart: Boolean);
type
  TFlashInfo = record
    cbSize: UINT;
    hwnd: HWND;
    dwFlags: DWORD;
    uCount: UINT;
    dwTimeout: DWORD;
  end;
  TFlashWindowEx = function(var Info: TFlashInfo): BOOL; stdcall;
var
  Info: TFlashInfo;
  F: TFlashWindowEx;
begin
  Pointer(F) := GetProcAddress(GetModuleHandle('user32.dll'), 'FlashWindowEx');
  if not Assigned(F) or not AForm.HandleAllocated then exit;
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.hwnd := AForm.Handle;
  if AStart then Info.dwFlags := 3 or 12; // caption and tray until foreground
  F(Info);
end;

procedure ShowWithoutFocus(AForm: TCustomForm);
var
  Previous: HWND;
  Pid: DWORD = 0;
begin
  if AForm.Visible then exit;
  Previous := GetForegroundWindow;
  GetWindowThreadProcessId(Previous, @Pid);
  AForm.WindowState := wsMinimized;
  AForm.Visible := True;
  // don't steal the focus while the user is typing in another chat window
  if Pid = GetCurrentProcessId then
    SetForegroundWindow(Previous);
end;

procedure SetupForm(AForm: TForm; AWidth, AHeight: Integer);
begin
  AForm.Font.Name := 'Segoe UI';
  AForm.Font.Height := -S(12);
  AForm.ClientWidth := S(AWidth);
  AForm.ClientHeight := S(AHeight);
  AForm.Position := poScreenCenter;
  AForm.Icon.Assign(AppIcon);
end;

function AddLabel(AParent: TWinControl; const AText: String; X, Y, W: Integer;
  AMuted: Boolean): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.SetBounds(S(X), S(Y), S(W), S(18));
  Result.ShowAccelChar := False;
  Result.Tag := Ord(AMuted); // see ApplyTheme
  Result.Caption := AText;
end;

function AddButton(AParent: TWinControl; const AText: String; X, Y, W: Integer;
  AKind: TUIButtonKind): TUIButton;
begin
  Result := TUIButton.Create(AParent);
  Result.Parent := AParent;
  Result.Kind := AKind;
  Result.SetBounds(S(X), S(Y), S(W), S(34));
  Result.Caption := AText;
end;

procedure AddItem(AMenu: TPopupMenu; const ACaption: String; AClick: TNotifyEvent;
  AEnabled: Boolean; ATag: Integer; AChecked: Boolean);
var
  M: TMenuItem;
begin
  M := TMenuItem.Create(AMenu);
  M.Caption := ACaption;
  M.OnClick := AClick;
  M.Enabled := AEnabled;
  M.Tag := ATag;
  M.Checked := AChecked;
  AMenu.Items.Add(M);
end;

procedure LoadAvatarFile(const AFileName: String; out RGB, Alpha: String);
var
  Pic: TPicture;
  Img: TLazIntfImage;
  X, Y, SX, SY, X1, X2, Y1, Y2, Side, OX, OY, N, I: Integer;
  SR, SG, SB, SA: Int64;
  C: TFPColor;
  HasAlpha: Boolean;
begin
  RGB := '';
  Alpha := '';
  Pic := TPicture.Create;
  Img := nil;
  try
    Pic.LoadFromFile(AFileName);
    Img := (Pic.Graphic as TRasterImage).CreateIntfImage;
    Side := Img.Width;
    if Img.Height > Side then Side := Img.Height;
    if (Img.Width = 0) or (Img.Height = 0) then exit;
    OX := (Side - Img.Width) div 2;   // keep the aspect ratio,
    OY := (Side - Img.Height) div 2;  // the rest is transparent
    SetLength(RGB, AVATAR_SIZE * AVATAR_SIZE * 3);
    SetLength(Alpha, AVATAR_SIZE * AVATAR_SIZE);
    HasAlpha := False;
    for Y := 0 to AVATAR_SIZE - 1 do
      for X := 0 to AVATAR_SIZE - 1 do begin
        X1 := Int64(X) * Side div AVATAR_SIZE;
        X2 := Int64(X + 1) * Side div AVATAR_SIZE - 1;
        if X2 < X1 then X2 := X1;
        Y1 := Int64(Y) * Side div AVATAR_SIZE;
        Y2 := Int64(Y + 1) * Side div AVATAR_SIZE - 1;
        if Y2 < Y1 then Y2 := Y1;
        SR := 0; SG := 0; SB := 0; SA := 0;
        for SY := Y1 to Y2 do
          for SX := X1 to X2 do
            if (SX >= OX) and (SY >= OY) and (SX - OX < Img.Width)
            and (SY - OY < Img.Height) then begin
              C := Img.Colors[SX - OX, SY - OY];
              Inc(SA, C.Alpha shr 8);
              Inc(SR, Int64(C.Red shr 8) * (C.Alpha shr 8));
              Inc(SG, Int64(C.Green shr 8) * (C.Alpha shr 8));
              Inc(SB, Int64(C.Blue shr 8) * (C.Alpha shr 8));
            end;
        N := (X2 - X1 + 1) * (Y2 - Y1 + 1);
        I := Y * AVATAR_SIZE + X;
        if SA > 0 then begin
          RGB[I * 3 + 1] := Chr(SR div SA);
          RGB[I * 3 + 2] := Chr(SG div SA);
          RGB[I * 3 + 3] := Chr(SB div SA);
        end
        else begin
          RGB[I * 3 + 1] := #0; RGB[I * 3 + 2] := #0; RGB[I * 3 + 3] := #0;
        end;
        Alpha[I + 1] := Chr(SA div N);
        if SA div N < 255 then HasAlpha := True;
      end;
    if not HasAlpha then Alpha := '';
  finally
    Img.Free;
    Pic.Free;
  end;
end;

var
  I: Integer;

finalization
  for I := 0 to High(Icons) do FreeAndNil(Icons[I]);

end.
