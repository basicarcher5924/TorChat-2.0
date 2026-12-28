; TorChat installer (per user, no administrator rights needed)
; makensis -DAPPDIR=<folder with torchat.exe and Tor\> -DOUTFILE=<setup.exe>
Unicode true
Target amd64-unicode
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "LogicLib.nsh"
!include "WordFunc.nsh"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\TorChat 2.0"

Name "TorChat 2.0"
OutFile "${OUTFILE}"
RequestExecutionLevel user
ManifestDPIAware true
InstallDir "$LOCALAPPDATA\Programs\TorChat 2.0"
InstallDirRegKey HKCU "${UNKEY}" "InstallLocation"

!define VERSION "2.0"
Var Update      ; 1: there is already a TorChat installed
Var OldVersion
Var WelcomeTitle
Var WelcomeText

VIProductVersion "${VERSION}.0.0"
VIAddVersionKey /LANG=0 "ProductName" "TorChat 2.0"
VIAddVersionKey /LANG=0 "FileDescription" "TorChat Setup"
VIAddVersionKey /LANG=0 "FileVersion" "${VERSION}.0.0"
VIAddVersionKey /LANG=0 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "CompanyName" "TorChat"
VIAddVersionKey /LANG=0 "OriginalFilename" "TorChat-Setup.exe"
VIAddVersionKey /LANG=0 "LegalCopyright" "GPLv3"

!define MUI_ICON "..\src\gui\torchat.ico"
!define MUI_UNICON "..\src\gui\torchat.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "wizard.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "wizard.bmp"
!define MUI_FINISHPAGE_RUN "$INSTDIR\torchat.exe"
!define MUI_WELCOMEPAGE_TITLE "$WelcomeTitle"
!define MUI_WELCOMEPAGE_TEXT "$WelcomeText"
!define MUI_PAGE_CUSTOMFUNCTION_SHOW WelcomeShow
!insertmacro MUI_PAGE_WELCOME
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipWhenUpdating
!insertmacro MUI_PAGE_LICENSE "..\LICENSE.txt"
!define MUI_PAGE_CUSTOMFUNCTION_PRE SkipWhenUpdating
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Spanish"
!insertmacro MUI_LANGUAGE "English"

LangString RUNNING ${LANG_SPANISH} "TorChat está abierto. Ciérrelo (Menú > Salir) y pulse Reintentar."
LangString RUNNING ${LANG_ENGLISH} "TorChat is running. Close it (Menu > Quit) and press Retry."
LangString KEPT ${LANG_SPANISH} "Su identidad y sus contactos se conservan en:$\r$\n$APPDATA\torchat2$\r$\n$\r$\nBorre esa carpeta si ya no los quiere."
LangString KEPT ${LANG_ENGLISH} "Your identity and contacts have been kept in:$\r$\n$APPDATA\torchat2$\r$\n$\r$\nDelete that folder if you do not want them any more."

LangString CLOSEIT ${LANG_SPANISH} "TorChat está abierto. ¿Cerrarlo ahora para continuar?"
LangString CLOSEIT ${LANG_ENGLISH} "TorChat is running. Close it now to continue?"
LangString W_TITLE ${LANG_SPANISH} "Instalar TorChat ${VERSION}"
LangString W_TITLE ${LANG_ENGLISH} "Install TorChat ${VERSION}"
LangString W_TEXT ${LANG_SPANISH} "Mensajería anónima y sin servidores a través de la red Tor.$\r$\n$\r$\nSe instala solo para su usuario y no necesita permisos de administrador."
LangString W_TEXT ${LANG_ENGLISH} "Anonymous messenger without servers, using the Tor network.$\r$\n$\r$\nIt is installed only for your user and needs no administrator rights."
LangString U_TITLE ${LANG_SPANISH} "Actualizar TorChat a la versión ${VERSION}"
LangString U_TITLE ${LANG_ENGLISH} "Update TorChat to version ${VERSION}"
LangString U_TEXT ${LANG_SPANISH} "Versión instalada: $OldVersion$\r$\nVersión nueva: ${VERSION}$\r$\n$\r$\nSu ID, sus contactos y su configuración se conservan.$\r$\n$\r$\nCarpeta: $INSTDIR"
LangString U_TEXT ${LANG_ENGLISH} "Installed version: $OldVersion$\r$\nNew version: ${VERSION}$\r$\n$\r$\nYour ID, your contacts and your settings will be kept.$\r$\n$\r$\nFolder: $INSTDIR"
LangString U_BUTTON ${LANG_SPANISH} "&Actualizar"
LangString U_BUTTON ${LANG_ENGLISH} "&Update"
LangString NEWER ${LANG_SPANISH} "Ya tiene una versión más nueva ($OldVersion). ¿Volver a la ${VERSION}?"
LangString NEWER ${LANG_ENGLISH} "A newer version ($OldVersion) is already installed. Go back to ${VERSION}?"

Function .onInit
  StrCpy $Update 0
  StrCpy $WelcomeTitle "$(W_TITLE)"
  StrCpy $WelcomeText "$(W_TEXT)"
  ReadRegStr $OldVersion HKCU "${UNKEY}" "DisplayVersion"
  ${If} $OldVersion != ""
  ${AndIf} ${FileExists} "$INSTDIR\torchat.exe"
    StrCpy $Update 1
    StrCpy $WelcomeTitle "$(U_TITLE)"
    StrCpy $WelcomeText "$(U_TEXT)"
    ${VersionCompare} "$OldVersion" "${VERSION}" $0
    ${If} $0 == 1
      MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2 "$(NEWER)" /SD IDNO IDYES +2
      Abort
    ${EndIf}
  ${EndIf}
FunctionEnd

Function SkipWhenUpdating
  ${If} $Update == 1
    Abort
  ${EndIf}
FunctionEnd

Function WelcomeShow
  ${If} $Update == 1
    GetDlgItem $0 $HWNDPARENT 1
    SendMessage $0 ${WM_SETTEXT} 0 "STR:$(U_BUTTON)"
  ${EndIf}
FunctionEnd

; A running program can not be opened for writing. Since version 3.1 TorChat
; can be asked to quit, older ones must be closed by the user.
!macro CheckRunning UN
Function ${UN}IsLocked ; $0 = 1: still running
  StrCpy $0 0
  ClearErrors
  ${If} ${FileExists} "$INSTDIR\torchat.exe"
    FileOpen $1 "$INSTDIR\torchat.exe" a
    ${If} ${Errors}
      StrCpy $0 1
    ${Else}
      FileClose $1
    ${EndIf}
  ${EndIf}
  ClearErrors
  ${If} ${FileExists} "$INSTDIR\Tor\tor.exe"
    FileOpen $1 "$INSTDIR\Tor\tor.exe" a
    ${If} ${Errors}
      StrCpy $0 1
    ${Else}
      FileClose $1
    ${EndIf}
  ${EndIf}
  ClearErrors
FunctionEnd

Function ${UN}CheckRunning
  Call ${UN}IsLocked
  ${If} $0 == 0
    Return
  ${EndIf}
  ReadRegStr $2 HKCU "${UNKEY}" "DisplayVersion"
  ${VersionCompare} "$2" "3.1" $3
  ${If} $3 != 2
    MessageBox MB_OKCANCEL|MB_ICONQUESTION "$(CLOSEIT)" /SD IDCANCEL IDOK +2
    Abort
    ExecWait '"$INSTDIR\torchat.exe" --quit'
    StrCpy $4 0
    ${Do}
      Sleep 250
      Call ${UN}IsLocked
      IntOp $4 $4 + 1
      ${If} $4 > 40
        ${ExitDo}
      ${EndIf}
    ${LoopUntil} $0 == 0
  ${EndIf}
  ${DoWhile} $0 == 1
    MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "$(RUNNING)" /SD IDCANCEL IDRETRY +2
    Abort
    Call ${UN}IsLocked
  ${Loop}
FunctionEnd
!macroend
!insertmacro CheckRunning ""
!insertmacro CheckRunning "un."

Section
  Call CheckRunning
  SetOutPath "$INSTDIR"
  File "${APPDIR}\torchat.exe"
  File "${APPDIR}\LEEME.txt"
  File "${APPDIR}\LICENSE.txt"
  SetOutPath "$INSTDIR\Tor"
  File "${APPDIR}\Tor\*.*"
  SetOutPath "$INSTDIR"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\TorChat 2.0.lnk" "$INSTDIR\torchat.exe"
  ${If} $Update == 0 ; maybe the user has deleted it
    CreateShortcut "$DESKTOP\TorChat 2.0.lnk" "$INSTDIR\torchat.exe"
  ${EndIf}
  WriteRegStr HKCU "${UNKEY}" "DisplayName" "TorChat 2.0"
  WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNKEY}" "Publisher" "TorChat"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\torchat.exe"
  WriteRegStr HKCU "${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNKEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${UNKEY}" "EstimatedSize" $0
SectionEnd

Section "Uninstall"
  Call un.CheckRunning
  Delete "$SMPROGRAMS\TorChat 2.0.lnk"
  Delete "$DESKTOP\TorChat 2.0.lnk"
  Delete "$INSTDIR\torchat.exe"
  Delete "$INSTDIR\LEEME.txt"
  Delete "$INSTDIR\LICENSE.txt"
  Delete "$INSTDIR\Tor\tor.exe"
  Delete "$INSTDIR\Tor\*.txt"
  RMDir "$INSTDIR\Tor"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"  ; only when empty, never the user's own files
  DeleteRegKey HKCU "${UNKEY}"
  IfFileExists "$APPDATA\torchat2\*.*" 0 +2
  MessageBox MB_OK|MB_ICONINFORMATION "$(KEPT)" /SD IDOK
SectionEnd
