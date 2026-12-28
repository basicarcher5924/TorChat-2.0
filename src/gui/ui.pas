{ TorChat - look and feel: colors (light and dark), antialiased drawing with
  GDI+, and the few flat controls the program needs.
  License: GPL version 3 or later }
unit ui;

{$mode objfpc}{$H+}
{$scopedenums off}

interface

uses
  Windows, Messages, LCLType, LMessages, Classes, SysUtils, Math, Forms, Controls,
  Graphics, StdCtrls, Registry;

type
  TThemeColor = (tcWindow, tcSidebar, tcCard, tcHover, tcSelected, tcText, tcMuted,
    tcBorder, tcAccent, tcAccentHover, tcOnAccent, tcDanger, tcDangerSoft,
    tcOnline, tcAway, tcXA, tcConnecting, tcOffline);

  TUIIcon = (icNone, icPlus, icMenu, icSend, icFile, icFlame, icCopy, icDown, icClock, icBomb);

  TUIButtonKind = (bkPrimary, bkSecondary, bkDanger, bkGhost, bkDangerGhost);

  { TUIForm, window with matching title bar }
  TUIForm = class(TForm)
  protected
    procedure CreateWnd; override;
  end;

  { TUIPanel, plain background with optional separator lines }
  TUIPanel = class(TCustomControl)
  public
    Back: TThemeColor;
    LineTop, LineBottom, LineRight: Boolean;
    OnPaintMore: TNotifyEvent;
    constructor Create(AOwner: TComponent); override;
    procedure Paint; override;
    property OnClick;
    property OnResize;
  end;

  { TUIButton }
  TUIButton = class(TCustomControl)
  strict private
    FHot, FDown: Boolean;
  protected
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure TextChanged; override;
    procedure EnabledChanged; override;
  public
    Kind: TUIButtonKind;
    Icon: TUIIcon;
    Back: TThemeColor;
    Selected: Boolean;
    LeftAlign: Boolean;
    ModalResult: TModalResult;
    constructor Create(AOwner: TComponent); override;
    procedure Click; override;
    procedure Paint; override;
    function IdealWidth: Integer;
  end;

  { TUICheck, switch or radio button with text }
  TUICheck = class(TCustomControl)
  strict private
    FChecked: Boolean;
    procedure SetChecked(AValue: Boolean);
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    Radio: Boolean; // radio buttons are switching off the others of their parent
    Back: TThemeColor;
    OnChange: TNotifyEvent;
    constructor Create(AOwner: TComponent); override;
    procedure Click; override;
    procedure Paint; override;
    property Checked: Boolean read FChecked write SetChecked;
  end;

  { TUIField, rounded frame around a native edit control }
  TUIField = class(TUIPanel)
  strict private
    procedure DoFocus(Sender: TObject);
  public
    Edit: TCustomEdit;
    procedure Attach(AEdit: TCustomEdit; AMultiLine: Boolean);
    procedure Paint; override;
    procedure Click; override;
    procedure Resize; override;
  end;

  { TUIProgress }
  TUIProgress = class(TCustomControl)
  strict private
    FPart: Double;
    procedure SetPart(AValue: Double);
  public
    constructor Create(AOwner: TComponent); override;
    procedure Paint; override;
    property Part: Double read FPart write SetPart; // 0..1
  end;

  { TUIScrollView, content that is painted by ourselves, with a slim scroll bar }
  TUIScrollView = class(TCustomControl)
  strict private
    FDragY, FDragTop: Integer;
    FDragging: Boolean;
    function ThumbRect: TRect;
  protected
    FTop: Integer;
    function ContentHeight: Integer; virtual; abstract;
    procedure PaintContent; virtual; abstract;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    Back: TThemeColor;
    constructor Create(AOwner: TComponent); override;
    procedure Paint; override;
    function MaxTop: Integer;
    procedure ScrollTo(ATop: Integer);
    property Dragging: Boolean read FDragging;
  end;

function S(N: Integer): Integer; // scale from 96 dpi to screen dpi
function TC(AColor: TThemeColor): TColor;
function IsDark: Boolean;
{ AName is 'light', 'dark' or empty: same as Windows. True if it has changed }
function SelectTheme(const AName: String): Boolean;
{ native controls don't know our colors, call it after creating or changing }
procedure ApplyTheme(AControl: TControl);
procedure ApplyThemeToAllForms;
{ context menus and scroll bars of Windows also in dark }
procedure AllowDarkMenus;
procedure ThemeWindow(AHandle: HWND; ARounded: Boolean = False);

procedure FillRound(C: TCanvas; const R: TRect; ARadius: Integer; AColor: TColor);
procedure FrameRound(C: TCanvas; const R: TRect; ARadius: Integer; AColor: TColor; AWidth: Single = 1);
procedure FillCircle(C: TCanvas; X, Y, ARadius: Single; AColor: TColor);
procedure DrawIcon(C: TCanvas; AIcon: TUIIcon; const R: TRect; AColor: TColor);
{ round avatar, or the first letter of the name if there is no avatar }
procedure DrawAvatar(C: TCanvas; X, Y, ASize: Integer; const RGB, Alpha, AName, AID: String);
{ text is UTF-8. Returns the height }
function DrawText(C: TCanvas; R: TRect; const AText: String; AFlags: UINT): Integer;
function MeasureText(C: TCanvas; const AText: String; AMaxWidth: Integer; AFlags: UINT): TSize;

const
  AVATAR_SIZE = 64;
  TEXT_WRAP = DT_WORDBREAK or DT_NOPREFIX or DT_EDITCONTROL or DT_EXPANDTABS;
  TEXT_LINE = DT_SINGLELINE or DT_NOPREFIX or DT_END_ELLIPSIS or DT_VCENTER;

implementation

{ ---- GDI+ (flat API) ---- }

type
  PGp = Pointer;
  TPointF = record X, Y: Single; end;
  PPointF = ^TPointF;
  TGdipInput = record
    Version: UINT32;
    DebugCallback: Pointer;
    NoThread, NoCodecs: BOOL;
  end;

const
  GP = 'gdiplus.dll';

function GdiplusStartup(out Token: ULONG_PTR; const Input: TGdipInput; Output: Pointer): Integer; stdcall; external GP;
procedure GdiplusShutdown(Token: ULONG_PTR); stdcall; external GP;
function GdipCreateFromHDC(DC: HDC; out G: PGp): Integer; stdcall; external GP;
function GdipDeleteGraphics(G: PGp): Integer; stdcall; external GP;
function GdipSetSmoothingMode(G: PGp; Mode: Integer): Integer; stdcall; external GP;
function GdipSetPixelOffsetMode(G: PGp; Mode: Integer): Integer; stdcall; external GP;
function GdipSetInterpolationMode(G: PGp; Mode: Integer): Integer; stdcall; external GP;
function GdipCreateSolidFill(Color: DWORD; out B: PGp): Integer; stdcall; external GP;
function GdipDeleteBrush(B: PGp): Integer; stdcall; external GP;
function GdipCreatePen1(Color: DWORD; Width: Single; MeasureUnit: Integer; out P: PGp): Integer; stdcall; external GP;
function GdipSetPenLineCap197819(P: PGp; StartCap, EndCap, DashCap: Integer): Integer; stdcall; external GP;
function GdipSetPenLineJoin(P: PGp; Join: Integer): Integer; stdcall; external GP;
function GdipDeletePen(P: PGp): Integer; stdcall; external GP;
function GdipCreatePath(Mode: Integer; out P: PGp): Integer; stdcall; external GP;
function GdipDeletePath(P: PGp): Integer; stdcall; external GP;
function GdipAddPathArc(P: PGp; X, Y, W, H, Start, Sweep: Single): Integer; stdcall; external GP;
function GdipAddPathLine2(P: PGp; Points: PPointF; Count: Integer): Integer; stdcall; external GP;
function GdipAddPathClosedCurve2(P: PGp; Points: PPointF; Count: Integer; Tension: Single): Integer; stdcall; external GP;
function GdipClosePathFigure(P: PGp): Integer; stdcall; external GP;
function GdipFillPath(G, B, P: PGp): Integer; stdcall; external GP;
function GdipDrawPath(G, Pen, P: PGp): Integer; stdcall; external GP;
function GdipFillEllipse(G, B: PGp; X, Y, W, H: Single): Integer; stdcall; external GP;
function GdipCreateBitmapFromScan0(W, H, Stride, Format: Integer; Scan0: Pointer; out Bmp: PGp): Integer; stdcall; external GP;
function GdipDisposeImage(Img: PGp): Integer; stdcall; external GP;
function GdipCreateTexture(Img: PGp; Wrap: Integer; out T: PGp): Integer; stdcall; external GP;
function GdipTranslateTextureTransform(T: PGp; X, Y: Single; Order: Integer): Integer; stdcall; external GP;
function GdipScaleTextureTransform(T: PGp; X, Y: Single; Order: Integer): Integer; stdcall; external GP;

var
  GdipToken: ULONG_PTR = 0;
  Dark: Boolean = False;
  ThemeKnown: Boolean = False;

const
  // $RRGGBB
  Colors: array[Boolean, TThemeColor] of DWORD = (
    // light: neutral greys, sober teal accent (deliberately not Teams purple)
    ($F3F4F4, $FFFFFF, $FFFFFF, $ECEEEE, $E1EDEB, $1A1D1E, $6A6F72,
     $E0E3E3, $1F6F6B, $185A57, $FFFFFF, $BF433F, $F6E7E6,
     $2E9E67, $D9922B, $CF5C4A, $3F82C4, $A6A9AA),
    // dark: neutral near-black, muted teal accent
    ($16181A, $1D2022, $23272A, $262A2D, $20302E, $EAECEC, $9AA0A2,
     $2C3033, $2E938A, $37A99F, $FFFFFF, $E0615C, $33201F,
     $34C27C, $E0A348, $E07A60, $5AA5EE, $70767A));

function S(N: Integer): Integer;
begin
  Result := MulDiv(N, Screen.PixelsPerInch, 96);
end;

function TC(AColor: TThemeColor): TColor;
var
  D: DWORD;
begin
  D := Colors[Dark, AColor];
  Result := TColor(((D and $FF) shl 16) or (D and $FF00) or (D shr 16));
end;

function IsDark: Boolean;
begin
  Result := Dark;
end;

function ARGB(AColor: TColor): DWORD;
var
  D: DWORD;
begin
  D := DWORD(ColorToRGB(AColor));
  Result := $FF000000 or ((D and $FF) shl 16) or (D and $FF00) or ((D shr 16) and $FF);
end;

{ ---- theme ---- }

function WindowsIsDark: Boolean;
var
  R: TRegistry;
begin
  Result := False;
  R := TRegistry.Create(KEY_READ);
  try
    try
      if R.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize')
      and R.ValueExists('AppsUseLightTheme') then
        Result := R.ReadInteger('AppsUseLightTheme') = 0;
    except
      // keep the light one
    end;
  finally
    R.Free;
  end;
end;

function SelectTheme(const AName: String): Boolean;
var
  New: Boolean;
begin
  case AName of
    'light': New := False;
    'dark': New := True;
  else
    New := WindowsIsDark;
  end;
  Result := (New <> Dark) or not ThemeKnown;
  Dark := New;
  ThemeKnown := True;
end;

procedure AllowDarkMenus;
type
  TSetMode = function(Mode: Integer): Integer; stdcall;
  TFlush = procedure; stdcall;
var
  Lib: HMODULE;
  F: TSetMode;
  Flush: TFlush;
begin
  // there is no official function for this, Windows 10 version 1903 and later
  // have it without a name. Explorer and many others are using it.
  if (Win32MajorVersion < 10) or (Win32BuildNumber < 18362) then exit;
  Lib := LoadLibrary('uxtheme.dll');
  Pointer(F) := GetProcAddress(Lib, PChar(135));     // SetPreferredAppMode
  Pointer(Flush) := GetProcAddress(Lib, PChar(136)); // FlushMenuThemes
  if not Assigned(F) or not Assigned(Flush) then exit;
  if Dark then F(2) else F(3); // force dark, force light
  Flush();
end;

procedure ThemeWindow(AHandle: HWND; ARounded: Boolean);
type
  TSetAttr = function(H: HWND; Attr: DWORD; Value: Pointer; Size: DWORD): HRESULT; stdcall;
var
  F: TSetAttr;
  V: DWORD;
begin
  Pointer(F) := GetProcAddress(LoadLibrary('dwmapi.dll'), 'DwmSetWindowAttribute');
  if not Assigned(F) then exit;
  V := Ord(Dark);
  F(AHandle, 20, @V, 4);  // dark title bar
  V := DWORD(TC(tcSidebar));
  F(AHandle, 35, @V, 4);  // color of the title bar
  if ARounded then begin
    V := 2;
    F(AHandle, 33, @V, 4); // rounded corners also without a title bar
  end;
end;

procedure ApplyTheme(AControl: TControl);
type
  TSetTheme = function(H: HWND; App, Id: PWideChar): HRESULT; stdcall;
var
  I: Integer;
  F: TSetTheme;
begin
  if AControl is TCustomForm then begin
    AControl.Color := TC(tcWindow);
    if TCustomForm(AControl).HandleAllocated then
      ThemeWindow(TCustomForm(AControl).Handle);
  end
  else if AControl is TCustomEdit then begin
    AControl.Color := TC(tcCard);
    AControl.Font.Color := TC(tcText);
    Pointer(F) := GetProcAddress(GetModuleHandle('uxtheme.dll'), 'SetWindowTheme');
    if Assigned(F) and TWinControl(AControl).HandleAllocated then
      if Dark then
        F(TWinControl(AControl).Handle, 'DarkMode_Explorer', nil)
      else
        F(TWinControl(AControl).Handle, 'Explorer', nil);
  end
  else if AControl is TLabel then begin
    if AControl.Tag = 1 then
      AControl.Font.Color := TC(tcMuted)
    else
      AControl.Font.Color := TC(tcText);
  end;
  if AControl is TWinControl then
    for I := 0 to TWinControl(AControl).ControlCount - 1 do
      ApplyTheme(TWinControl(AControl).Controls[I]);
  AControl.Invalidate;
end;

procedure ApplyThemeToAllForms;
var
  I: Integer;
begin
  AllowDarkMenus;
  for I := 0 to Screen.CustomFormCount - 1 do
    ApplyTheme(Screen.CustomForms[I]);
end;

{ ---- drawing ---- }

function BeginDraw(C: TCanvas): PGp;
begin
  Result := nil;
  if GdipCreateFromHDC(C.Handle, Result) <> 0 then exit(nil);
  GdipSetSmoothingMode(Result, 4);     // antialiasing
  GdipSetPixelOffsetMode(Result, 4);   // half
  GdipSetInterpolationMode(Result, 7); // high quality bicubic
end;

function RoundPath(X, Y, W, H, Radius: Single): PGp;
var
  D: Single;
begin
  D := Min(Radius * 2, Min(W, H));
  GdipCreatePath(0, Result);
  if D < 1 then D := 1;
  GdipAddPathArc(Result, X, Y, D, D, 180, 90);
  GdipAddPathArc(Result, X + W - D, Y, D, D, 270, 90);
  GdipAddPathArc(Result, X + W - D, Y + H - D, D, D, 0, 90);
  GdipAddPathArc(Result, X, Y + H - D, D, D, 90, 90);
  GdipClosePathFigure(Result);
end;

procedure FillRound(C: TCanvas; const R: TRect; ARadius: Integer; AColor: TColor);
var
  G, B, P: PGp;
begin
  G := BeginDraw(C);
  if G = nil then exit;
  GdipCreateSolidFill(ARGB(AColor), B);
  P := RoundPath(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top, ARadius);
  GdipFillPath(G, B, P);
  GdipDeletePath(P);
  GdipDeleteBrush(B);
  GdipDeleteGraphics(G);
end;

procedure FrameRound(C: TCanvas; const R: TRect; ARadius: Integer; AColor: TColor; AWidth: Single);
var
  G, Pen, P: PGp;
  H: Single;
begin
  G := BeginDraw(C);
  if G = nil then exit;
  H := AWidth / 2;
  GdipCreatePen1(ARGB(AColor), AWidth, 2, Pen);
  P := RoundPath(R.Left + H, R.Top + H, R.Right - R.Left - AWidth,
    R.Bottom - R.Top - AWidth, ARadius);
  GdipDrawPath(G, Pen, P);
  GdipDeletePath(P);
  GdipDeletePen(Pen);
  GdipDeleteGraphics(G);
end;

procedure FillCircle(C: TCanvas; X, Y, ARadius: Single; AColor: TColor);
var
  G, B: PGp;
begin
  G := BeginDraw(C);
  if G = nil then exit;
  GdipCreateSolidFill(ARGB(AColor), B);
  GdipFillEllipse(G, B, X - ARadius, Y - ARadius, ARadius * 2, ARadius * 2);
  GdipDeleteBrush(B);
  GdipDeleteGraphics(G);
end;

procedure DrawIcon(C: TCanvas; AIcon: TUIIcon; const R: TRect; AColor: TColor);
var
  G, B, Pen: PGp;
  Z, OX, OY: Single;
  Pts: array[0..63] of TPointF;
  N: Integer;

  procedure P(X, Y: Single);
  begin
    Pts[N].X := OX + X * Z;
    Pts[N].Y := OY + Y * Z;
    Inc(N);
  end;

  procedure Half(CX, CY, Radius, FromAngle: Single); // half circle
  var
    I: Integer;
    A: Single;
  begin
    for I := 0 to 12 do begin
      A := (FromAngle + I * 15) * Pi / 180;
      P(CX + Radius * Cos(A), CY + Radius * Sin(A));
    end;
  end;

  procedure Stroke(AClose: Boolean = False);
  var
    Path: PGp;
  begin
    GdipCreatePath(0, Path);
    GdipAddPathLine2(Path, @Pts[0], N);
    if AClose then GdipClosePathFigure(Path);
    GdipDrawPath(G, Pen, Path);
    GdipDeletePath(Path);
    N := 0;
  end;

  procedure Fill(ACurve: Boolean);
  var
    Path: PGp;
  begin
    GdipCreatePath(0, Path);
    if ACurve then
      GdipAddPathClosedCurve2(Path, @Pts[0], N, 0.45)
    else begin
      GdipAddPathLine2(Path, @Pts[0], N);
      GdipClosePathFigure(Path);
    end;
    GdipFillPath(G, B, Path);
    GdipDeletePath(Path);
    N := 0;
  end;

  procedure Dot(X, Y, Radius: Single);
  begin
    GdipFillEllipse(G, B, OX + (X - Radius) * Z, OY + (Y - Radius) * Z,
      Radius * 2 * Z, Radius * 2 * Z);
  end;

  procedure Box(X, Y, W, H: Single);
  var
    Path: PGp;
  begin
    Path := RoundPath(OX + X * Z, OY + Y * Z, W * Z, H * Z, 2 * Z);
    GdipDrawPath(G, Pen, Path);
    GdipDeletePath(Path);
  end;

begin
  G := BeginDraw(C);
  if G = nil then exit;
  N := 0;
  Z := (R.Right - R.Left) / 24; // everything is designed on a 24*24 grid
  OX := R.Left;
  OY := R.Top;
  GdipCreateSolidFill(ARGB(AColor), B);
  GdipCreatePen1(ARGB(AColor), 2 * Z, 2, Pen);
  GdipSetPenLineCap197819(Pen, 2, 2, 0);
  GdipSetPenLineJoin(Pen, 2);
  case AIcon of
    icPlus: begin
      P(12, 5); P(12, 19); Stroke;
      P(5, 12); P(19, 12); Stroke;
    end;
    icMenu: begin
      Dot(5, 12, 1.8); Dot(12, 12, 1.8); Dot(19, 12, 1.8);
    end;
    icSend: begin
      P(4, 4); P(21.5, 12); P(4, 20); P(7.5, 12); Fill(False);
    end;
    icFile: begin // paper clip
      P(21.44, 11.05); Half(8, 16, 6, 45); Half(15.78, 5.39, 4, 225);
      Half(8, 16, 2, 45); P(15.07, 6.1); Stroke;
    end;
    icFlame: begin
      P(12.6, 2); P(14.8, 7); P(18.6, 11.4); P(18.6, 17.6); P(12, 22);
      P(5.4, 17.6); P(5.6, 12); P(8.2, 9); P(9.8, 11.4); P(11.6, 7.2);
      Fill(True);
    end;
    icCopy: begin
      Box(9, 9, 11, 11);
      P(5, 15); P(4, 15); P(4, 4); P(15, 4); P(15, 5); Stroke;
    end;
    icDown: begin
      P(7, 10); P(12, 15); P(17, 10); Stroke;
    end;
    icClock: begin
      Half(12, 12, 9, 0); Half(12, 12, 9, 180); Stroke(True);
      P(12, 7); P(12, 12); P(15.5, 14); Stroke;
    end;
    icBomb: begin
      Dot(9.6, 16.2, 6.9);
      P(12.8, 10.4); P(14.4, 9.1); Stroke;
      P(13.6, 9.6); P(15.4, 8.3); P(15.7, 6.1); P(17.2, 5.2); Stroke;
      P(18.1, 2.2); P(18.7, 4.1); P(20.6, 4.7); P(18.7, 5.3);
      P(18.1, 7.2); P(17.5, 5.3); P(15.6, 4.7); P(17.5, 4.1);
      Fill(False);
    end;
  end;
  GdipDeletePen(Pen);
  GdipDeleteBrush(B);
  GdipDeleteGraphics(G);
end;

procedure DrawAvatar(C: TCanvas; X, Y, ASize: Integer; const RGB, Alpha, AName, AID: String);
const
  Palette: array[0..7] of DWORD = ($3C7E78, $2F9E8F, $B05E7E, $C98A2B, $4B86D9,
    $8E5BC0, $5C9A45, $C9614A);
var
  G, B, Img, T: PGp;
  Pixels: array of Byte;
  I, H: Integer;
  D: DWORD;
  W: UnicodeString;
  R: TRect;
begin
  H := 0;
  for I := 1 to Length(AID) do H := (H * 31 + Ord(AID[I])) and $FFFFFF;
  D := Palette[H and 7];
  if Length(RGB) <> AVATAR_SIZE * AVATAR_SIZE * 3 then begin
    FillCircle(C, X + ASize / 2, Y + ASize / 2, ASize / 2,
      TColor(((D and $FF) shl 16) or (D and $FF00) or (D shr 16)));
    W := UnicodeUpperCase(UTF8Decode(AName));
    if W = '' then W := '?';
    // don't cut an emoji into two halves
    if (Ord(W[1]) >= $D800) and (Ord(W[1]) < $DC00) then
      W := Copy(W, 1, 2)
    else
      W := Copy(W, 1, 1);
    C.Font.Height := -Round(ASize * 0.42);
    C.Font.Style := [fsBold];
    C.Font.Color := clWhite;
    C.Brush.Style := bsClear;
    R := Rect(X, Y, X + ASize, Y + ASize);
    DrawTextW(C.Handle, PWideChar(W), -1, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    exit;
  end;
  SetLength(Pixels, AVATAR_SIZE * AVATAR_SIZE * 4);
  for I := 0 to AVATAR_SIZE * AVATAR_SIZE - 1 do begin
    Pixels[I * 4] := Ord(RGB[I * 3 + 3]);
    Pixels[I * 4 + 1] := Ord(RGB[I * 3 + 2]);
    Pixels[I * 4 + 2] := Ord(RGB[I * 3 + 1]);
    if Length(Alpha) = AVATAR_SIZE * AVATAR_SIZE then
      Pixels[I * 4 + 3] := Ord(Alpha[I + 1])
    else
      Pixels[I * 4 + 3] := 255;
  end;
  G := BeginDraw(C);
  if G = nil then exit;
  GdipCreateSolidFill(ARGB(TC(tcBorder)), B); // behind transparent avatars
  GdipFillEllipse(G, B, X, Y, ASize, ASize);
  GdipDeleteBrush(B);
  if GdipCreateBitmapFromScan0(AVATAR_SIZE, AVATAR_SIZE, AVATAR_SIZE * 4, $26200A,
    @Pixels[0], Img) = 0 then begin
    if GdipCreateTexture(Img, 3, T) = 0 then begin
      GdipTranslateTextureTransform(T, X, Y, 0);
      GdipScaleTextureTransform(T, ASize / AVATAR_SIZE, ASize / AVATAR_SIZE, 0);
      GdipFillEllipse(G, T, X, Y, ASize, ASize);
      GdipDeleteBrush(T);
    end;
    GdipDisposeImage(Img);
  end;
  GdipDeleteGraphics(G);
end;

var
  GMeasureBmp: TBitmap = nil; // off-screen canvas for reliable text measuring

function DrawText(C: TCanvas; R: TRect; const AText: String; AFlags: UINT): Integer;
begin
  C.Brush.Style := bsClear;
  Result := DrawTextW(C.Handle, PWideChar(UTF8Decode(AText)), -1, R, AFlags);
end;

function MeasureText(C: TCanvas; const AText: String; AMaxWidth: Integer; AFlags: UINT): TSize;
// DrawTextW(...DT_CALCRECT) only computes a size while the control is actually
// painting; called from layout code (e.g. when a chat message is added) it does
// nothing and reports a height of 0, which clipped the message text. So we do
// not use it here. GetTextExtentPoint32W works on any DC, so we measure on an
// off-screen bitmap canvas (its memory DC is always valid) and word-wrap by
// hand, which mirrors DT_WORDBREAK closely enough for our plain chat text.
var
  MC: TCanvas;
  W: WideString;
  lineH, maxW, lines, i, len, lineStart, lastSpace: Integer;

  function WidthOf(AStart, ACount: Integer): Integer;
  var
    Sz: TSize;
  begin
    if ACount <= 0 then exit(0);
    GetTextExtentPoint32W(MC.Handle, @W[AStart], ACount, Sz);
    Result := Sz.cx;
  end;

  procedure Commit(AStart, ACount: Integer);
  begin
    if WidthOf(AStart, ACount) > maxW then maxW := WidthOf(AStart, ACount);
    Inc(lines);
  end;

begin
  if GMeasureBmp = nil then begin
    GMeasureBmp := TBitmap.Create;
    GMeasureBmp.SetSize(1, 1);
  end;
  MC := GMeasureBmp.Canvas;
  MC.Font := C.Font;
  lineH := MC.TextHeight('Ag'); // also realizes the font into the DC
  W := UTF8Decode(AText);
  len := Length(W);

  if (AFlags and DT_SINGLELINE) <> 0 then begin
    Result.cx := WidthOf(1, len);
    Result.cy := lineH;
    exit;
  end;

  maxW := 0;
  lines := 0;
  lineStart := 1;
  lastSpace := 0;
  i := 1;
  while i <= len do begin
    if W[i] = #10 then begin           // explicit line break
      Commit(lineStart, i - lineStart);
      lineStart := i + 1; lastSpace := 0; Inc(i); Continue;
    end;
    if W[i] = #13 then begin Inc(i); Continue; end;
    if (W[i] = ' ') or (W[i] = #9) then lastSpace := i;
    if WidthOf(lineStart, i - lineStart + 1) > AMaxWidth then begin
      if lastSpace > lineStart then begin
        Commit(lineStart, lastSpace - lineStart);  // wrap at the last space
        lineStart := lastSpace + 1; lastSpace := 0;
        Continue;                                   // re-test W[i] on the new line
      end
      else if i > lineStart then begin
        Commit(lineStart, i - lineStart);           // long word: hard break
        lineStart := i; lastSpace := 0;
        Continue;
      end
      else begin
        Commit(lineStart, 1);                        // single glyph wider than line
        lineStart := i + 1; lastSpace := 0; Inc(i); Continue;
      end;
    end;
    Inc(i);
  end;
  Commit(lineStart, len - lineStart + 1);            // final line
  if lines < 1 then lines := 1;

  Result.cx := maxW;
  Result.cy := lines * lineH;
end;

{ TUIForm }

procedure TUIForm.CreateWnd;
begin
  inherited CreateWnd;
  ThemeWindow(Handle);
end;

{ TUIPanel }

constructor TUIPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];
  DoubleBuffered := True;
end;

procedure TUIPanel.Paint;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(Back);
  Canvas.FillRect(ClientRect);
  Canvas.Brush.Color := TC(tcBorder);
  if LineTop then Canvas.FillRect(0, 0, Width, 1);
  if LineBottom then Canvas.FillRect(0, Height - 1, Width, Height);
  if LineRight then Canvas.FillRect(Width - 1, 0, Width, Height);
  if Assigned(OnPaintMore) then OnPaintMore(Self);
end;

{ TUIButton }

constructor TUIButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque] - [csDoubleClicks];
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
end;

procedure TUIButton.MouseEnter;
begin
  inherited MouseEnter;
  FHot := True;
  Invalidate;
end;

procedure TUIButton.MouseLeave;
begin
  inherited MouseLeave;
  FHot := False;
  Invalidate;
end;

procedure TUIButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  FDown := Button = mbLeft;
  Invalidate;
end;

procedure TUIButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDown := False;
  Invalidate;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TUIButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_SPACE) or (Key = VK_RETURN) then begin
    Key := 0;
    Click;
  end
  else
    inherited KeyDown(Key, Shift);
end;

procedure TUIButton.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TUIButton.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TUIButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TUIButton.EnabledChanged;
begin
  inherited EnabledChanged;
  Invalidate;
end;

procedure TUIButton.Click;
var
  F: TCustomForm;
begin
  if not Enabled then exit;
  inherited Click;
  if ModalResult <> mrNone then begin
    F := GetParentForm(Self);
    if Assigned(F) then F.ModalResult := ModalResult;
  end;
end;

function TUIButton.IdealWidth: Integer;
begin
  HandleNeeded;
  Canvas.Font := Font;
  Result := MeasureText(Canvas, Caption, 4000, DT_SINGLELINE or DT_NOPREFIX).cx + S(28);
  if Icon <> icNone then Inc(Result, S(22));
end;

procedure TUIButton.Paint;
var
  R, IR: TRect;
  Fill, Ink: TColor;
  W, X, Rad: Integer;
  HasFill: Boolean;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(Back);
  Canvas.FillRect(ClientRect);
  R := ClientRect;
  Rad := S(8);
  if (Caption = '') and (Width = Height) then Rad := Width div 2; // round icon button
  HasFill := True;
  Ink := TC(tcText);
  Fill := TC(tcCard);
  case Kind of
    bkPrimary: begin
      Ink := TC(tcOnAccent);
      Fill := TC(tcAccent);
      if FHot or FDown then Fill := TC(tcAccentHover);
    end;
    bkDanger: begin
      Ink := clWhite;
      Fill := TC(tcDanger);
    end;
    bkSecondary:
      if FHot or FDown then Fill := TC(tcHover);
    bkGhost, bkDangerGhost: begin
      if Selected then Fill := TC(tcSelected)
      else if FHot or FDown then Fill := TC(tcHover)
      else HasFill := False;
      if Kind = bkDangerGhost then begin
        Ink := TC(tcDanger);
        if HasFill then Fill := TC(tcDangerSoft);
      end;
    end;
  end;
  if not Enabled then begin
    Ink := TC(tcMuted);
    if Kind in [bkPrimary, bkDanger] then Fill := TC(tcBorder);
  end;
  if HasFill then FillRound(Canvas, R, Rad, Fill);
  if Kind = bkSecondary then FrameRound(Canvas, R, Rad, TC(tcBorder));
  if Focused and (Kind <> bkPrimary) then FrameRound(Canvas, R, Rad, TC(tcAccent), 1.5);
  if Focused and (Kind = bkPrimary) then begin
    IR := R;
    InflateRect(IR, -S(2), -S(2));
    FrameRound(Canvas, IR, Rad - S(2), Ink);
  end;

  Canvas.Font := Font;
  Canvas.Font.Color := Ink;
  if Kind in [bkPrimary, bkDanger] then Canvas.Font.Style := [fsBold];
  W := 0;
  if Caption <> '' then
    W := MeasureText(Canvas, Caption, 4000, DT_SINGLELINE or DT_NOPREFIX).cx;
  if Icon <> icNone then begin
    Inc(W, S(18));
    if Caption <> '' then Inc(W, S(6));
  end;
  X := (Width - W) div 2;
  if LeftAlign or (X < S(6)) then X := S(12);
  if (Caption = '') and (Icon <> icNone) then X := (Width - S(18)) div 2;
  if Icon <> icNone then begin
    IR := Bounds(X, (Height - S(18)) div 2, S(18), S(18));
    if (Icon = icDown) and LeftAlign then // the arrow of a drop down list
      IR := Bounds(Width - S(26), (Height - S(14)) div 2, S(14), S(14))
    else
      Inc(X, S(24));
    DrawIcon(Canvas, Icon, IR, Ink);
  end;
  if Caption <> '' then
    DrawText(Canvas, Rect(X, 0, Width - S(4), Height), Caption, TEXT_LINE);
end;

{ TUICheck }

constructor TUICheck.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque] - [csDoubleClicks];
  DoubleBuffered := True;
  TabStop := True;
  Cursor := crHandPoint;
end;

procedure TUICheck.SetChecked(AValue: Boolean);
var
  I: Integer;
begin
  if FChecked = AValue then exit;
  FChecked := AValue;
  if Radio and AValue and Assigned(Parent) then
    for I := 0 to Parent.ControlCount - 1 do
      if (Parent.Controls[I] <> Self) and (Parent.Controls[I] is TUICheck)
      and TUICheck(Parent.Controls[I]).Radio then
        TUICheck(Parent.Controls[I]).Checked := False;
  Invalidate;
  if Assigned(OnChange) then OnChange(Self);
end;

procedure TUICheck.Click;
begin
  inherited Click;
  if Radio then Checked := True else Checked := not Checked;
end;

procedure TUICheck.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Key = VK_SPACE then begin
    Key := 0;
    Click;
  end
  else
    inherited KeyDown(Key, Shift);
end;

procedure TUICheck.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TUICheck.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TUICheck.Paint;
var
  Y: Integer;
  R: TRect;
  C: TColor;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(Back);
  Canvas.FillRect(ClientRect);
  Y := Height div 2;
  if FChecked then C := TC(tcAccent) else C := TC(tcOffline);
  if Radio then begin
    FillCircle(Canvas, S(10), Y, S(9), C);
    if not FChecked then
      FillCircle(Canvas, S(10), Y, S(9) - 1.5, TC(tcCard))
    else
      FillCircle(Canvas, S(10), Y, S(4), clWhite);
    R := Rect(S(28), 0, Width, Height);
  end
  else begin
    R := Rect(0, Y - S(10), S(36), Y + S(10));
    FillRound(Canvas, R, S(10), C);
    if FChecked then
      FillCircle(Canvas, S(26), Y, S(7), clWhite)
    else
      FillCircle(Canvas, S(10), Y, S(7), clWhite);
    if Focused then FrameRound(Canvas, R, S(10), TC(tcText));
    R := Rect(S(46), 0, Width, Height);
  end;
  Canvas.Font := Font;
  Canvas.Font.Color := TC(tcText);
  if Radio and Focused then Canvas.Font.Style := [fsUnderline];
  if MeasureText(Canvas, Caption, 4000, DT_SINGLELINE or DT_NOPREFIX).cx > R.Right - R.Left then begin
    R.Top := (Height - MeasureText(Canvas, Caption, R.Right - R.Left, TEXT_WRAP).cy) div 2;
    DrawText(Canvas, R, Caption, TEXT_WRAP);
  end
  else
    DrawText(Canvas, R, Caption, TEXT_LINE);
end;

{ TUIField }

procedure TUIField.Attach(AEdit: TCustomEdit; AMultiLine: Boolean);
begin
  Edit := AEdit;
  AEdit.Parent := Self;
  AEdit.AutoSize := False; // or it fights with Resize about the height
  AEdit.BorderStyle := bsNone;
  AEdit.OnEnter := @DoFocus;
  AEdit.OnExit := @DoFocus;
  Tag := Ord(AMultiLine);
  Cursor := crIBeam;
  Resize;
end;

procedure TUIField.DoFocus(Sender: TObject);
begin
  Invalidate;
end;

procedure TUIField.Resize;
var
  H: Integer;
begin
  inherited Resize;
  if not Assigned(Edit) then exit;
  if Tag = 1 then
    Edit.SetBounds(S(12), S(9), Width - S(16), Height - S(16))
  else begin
    H := Abs(Font.Height) + S(6);
    if Font.Height = 0 then H := S(19);
    Edit.SetBounds(S(10), (Height - H) div 2, Width - S(20), H);
  end;
end;

procedure TUIField.Paint;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(Back);
  Canvas.FillRect(ClientRect);
  FillRound(Canvas, ClientRect, S(8), TC(tcCard));
  if Assigned(Edit) and Edit.Focused then
    FrameRound(Canvas, ClientRect, S(8), TC(tcAccent), 1.5)
  else
    FrameRound(Canvas, ClientRect, S(8), TC(tcBorder));
end;

procedure TUIField.Click;
begin
  inherited Click;
  if Assigned(Edit) and Edit.CanFocus then Edit.SetFocus;
end;

{ TUIProgress }

constructor TUIProgress.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
end;

procedure TUIProgress.SetPart(AValue: Double);
begin
  FPart := EnsureRange(AValue, 0, 1);
  Invalidate;
end;

procedure TUIProgress.Paint;
var
  R: TRect;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(tcWindow);
  Canvas.FillRect(ClientRect);
  R := ClientRect;
  FillRound(Canvas, R, Height div 2, TC(tcBorder));
  R.Right := Round(Width * FPart);
  if R.Right >= Height then FillRound(Canvas, R, Height div 2, TC(tcAccent));
end;

{ TUIScrollView }

constructor TUIScrollView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
end;

function TUIScrollView.MaxTop: Integer;
begin
  Result := Max(0, ContentHeight - ClientHeight);
end;

procedure TUIScrollView.ScrollTo(ATop: Integer);
begin
  FTop := EnsureRange(ATop, 0, MaxTop);
  Invalidate;
end;

function TUIScrollView.ThumbRect: TRect;
var
  H, Y: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if MaxTop = 0 then exit;
  H := Max(S(32), Int64(ClientHeight) * ClientHeight div ContentHeight);
  Y := Int64(ClientHeight - H) * FTop div MaxTop;
  Result := Rect(ClientWidth - S(8), Y + S(2), ClientWidth - S(2), Y + H - S(2));
end;

procedure TUIScrollView.Paint;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := TC(Back);
  Canvas.FillRect(ClientRect);
  FTop := EnsureRange(FTop, 0, MaxTop);
  PaintContent;
  if MaxTop > 0 then FillRound(Canvas, ThumbRect, S(3), TC(tcOffline));
end;

function TUIScrollView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Result := True;
  ScrollTo(FTop - WheelDelta * S(60) div 120);
end;

procedure TUIScrollView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  R: TRect;
begin
  R := ThumbRect;
  if (Button = mbLeft) and (MaxTop > 0) and (X >= R.Left - S(4)) then begin
    if (Y < R.Top) or (Y > R.Bottom) then
      ScrollTo(FTop + Sign(Y - R.Top) * ClientHeight);
    FDragging := True;
    FDragY := Y;
    FDragTop := FTop;
  end
  else
    inherited MouseDown(Button, Shift, X, Y);
end;

procedure TUIScrollView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  R: TRect;
begin
  if FDragging then begin
    R := ThumbRect;
    if ClientHeight > R.Bottom - R.Top + S(4) then
      ScrollTo(FDragTop + Int64(Y - FDragY) * MaxTop
        div (ClientHeight - (R.Bottom - R.Top + S(4))));
  end
  else
    inherited MouseMove(Shift, X, Y);
end;

procedure TUIScrollView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FDragging then
    FDragging := False
  else
    inherited MouseUp(Button, Shift, X, Y);
end;

var
  Input: TGdipInput;

initialization
  FillChar(Input, SizeOf(Input), 0);
  Input.Version := 1;
  GdiplusStartup(GdipToken, Input, nil);

finalization
  if GdipToken <> 0 then GdiplusShutdown(GdipToken);
  FreeAndNil(GMeasureBmp);

end.
