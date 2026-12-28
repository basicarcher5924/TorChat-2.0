{ TorChat - An anonymous p2p instant messenger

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

{ command line:
    --profile=NAME   use a separate identity and buddy list
    --portable       store everything in the folder of torchat.exe (also
                     if there is a file portable.txt in this folder)
    --quit           close the TorChat that was started from this folder,
                     used by the installer before an update
    --debug=FILE     write a debug log (contains sensitive information!) }
program torchat;

{$mode objfpc}{$H+}
{$SETPEOPTFLAGS $8140} // address randomisation, no execution of data

uses
  Interfaces, // this includes the LCL widgetset
  Windows, Classes, SysUtils, Forms, Translations,
  tc_config, tc_interface, tc_misc, tc_crypto, tc_vault, dialogs_tc, ui, main;

{$R torchat.res}

function AllowSetForegroundWindow(Pid: DWORD): BOOL; stdcall; external 'user32.dll';

var
  LockFile: THandle;
  ProfileDataDir: String;

procedure SetupOutput;
var
  FileName: String;
begin
  // all the debug output goes to nowhere unless explicitly wanted
  FileName := Application.GetOptionValue('debug');
  if FileName = '' then FileName := 'NUL';
  {$I-}
  AssignFile(Output, FileName);
  Rewrite(Output);
  if IOResult <> 0 then begin
    AssignFile(Output, 'NUL');
    Rewrite(Output);
  end;
end;

function ReadResource(const AName: String): String;
var
  R: TResourceStream;
begin
  R := TResourceStream.Create(HInstance, AName, RT_RCDATA);
  try
    SetLength(Result, R.Size);
    R.ReadBuffer(Result[1], R.Size);
  finally
    R.Free;
  end;
end;

procedure LoadSpanish;
var
  Text, Own: String;
  Stream: TStringStream;
  PO: TPOFile;
begin
  // Translating twice would reset the strings of the first file, therefore
  // both are joined (without the header of the second one).
  Text := ReadResource('PO_LCL_ES');
  Own := ReadResource('PO_ES');
  Delete(Own, 1, Pos(#10#10, Own));
  Stream := TStringStream.Create(Text + #10 + Own);
  PO := TPOFile.Create(Stream);
  try
    TranslateResourceStrings(PO);
  finally
    PO.Free;
    Stream.Free;
  end;
end;

procedure SetupLanguage(const ALang: String);
begin
  if (ALang = 'es')
  or ((ALang = '') and (GetUserDefaultLangID and $3FF = LANG_SPANISH)) then
    LoadSpanish;
end;

procedure Startup;
var
  Dir: String;
  C: Char;
  Config: IClientConfig;
begin
  for C in Application.GetOptionValue('profile') do
    if C in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_'] then
      ProfileName := ProfileName + C;
  Dir := ExtractFilePath(ParamStr(0));
  WM_QUIT_TORCHAT := RegisterWindowMessageW(PWideChar(UnicodeLowerCase(
    UTF8Decode('TorChat_quit_' + Dir))));
  if Application.HasOption('quit') then begin
    PostMessage(HWND_BROADCAST, WM_QUIT_TORCHAT, 0, 0);
    Halt(0);
  end;
  if Application.HasOption('portable') or FileExists(Dir + 'portable.txt') then
    SetForcedPathAppdata(Dir);

  // Work out the profile directory directly (TClientConfig.DataDir uses the
  // same rule) so we can unlock an encrypted profile before anything reads it.
  ProfileDataDir := ConcatPaths([GetPathAppData, 'torchat2']);
  if ProfileName <> '' then
    ProfileDataDir := ProfileDataDir + '_' + ProfileName;
  CryptoOK := CryptoSelfTest;
  if VaultIsLocked(ProfileDataDir) then begin
    SetupLanguage('');   // from the OS, config is still locked
    SelectTheme('');
    AllowDarkMenus;
    if not CryptoOK then begin
      MessageBoxW(0, PWideChar(UTF8Decode('This build cannot open an encrypted profile.')),
        PWideChar(UnicodeString('TorChat')), 16);
      Halt(1);
    end;
    if not UnlockProfileDialog(ProfileDataDir) then
      Halt(0); // the user cancelled the passphrase prompt
  end;

  Config := TClientConfig.Create(ProfileName);
  SetupLanguage(Config.GetString('Language'));
  SelectTheme(Config.GetString('Theme'));
  AllowDarkMenus;
  Application.ShowMainForm := Config.GetInt('StartHidden', 0) = 0;

  // only one instance per profile, a second one will just show the first
  WM_SHOW_TORCHAT := RegisterWindowMessageW(PWideChar(UTF8Decode('TorChat_show_' + Config.DataDir)));
  LockFile := FileCreate(ConcatPaths([Config.DataDir, 'lock']), fmShareExclusive, 0);
  if LockFile = THandle(-1) then begin
    AllowSetForegroundWindow(DWORD(-1));
    PostMessage(HWND_BROADCAST, WM_SHOW_TORCHAT, 0, 0);
    Halt(0);
  end;
end;

begin
  SetupOutput;
  RequireDerivedFormResource := False;
  Application.Title := 'TorChat 2.0';
  Application.Scaled := False; // the forms are scaling themselves
  Application.Initialize;
  Startup;
  Application.MainFormOnTaskBar := True;
  Application.CreateForm(TFMain, FMain);
  Application.Run;
  FreeAndNil(FMain); // frees the client, which stops Tor and releases its key file
  if PanicRequested then begin
    if LockFile <> THandle(-1) then FileClose(LockFile); // release our own lock file
    SecureWipeDir(ProfileDataDir);
  end
  else if VaultHasPass and CryptoOK then
    VaultLock(ProfileDataDir, VaultPass);     // re-encrypt the profile at rest

  WaitForWipes(30);
end.
