{ TorChat - file transfer window. License: GPL version 3 or later }
unit transfer_form;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Dialogs,
  tc_interface, tc_filetransfer, ui;

type
  TTransferForm = class;

  { TGuiFileTransfer }
  TGuiFileTransfer = class(TFileTransfer)
  strict private
    function Form: TTransferForm;
  public
    procedure OnStartSending; override;
    procedure OnProgressSending; override;
    procedure OnCancelSending; override;
    procedure OnCompleteSending; override;
    procedure OnStartReceiving; override;
    procedure OnProgressReceiving; override;
    procedure OnCancelReceiving; override;
    procedure OnCompleteReceiving; override;
  end;

  { TTransferForm }
  TTransferForm = class(TUIForm)
  strict private
    FTransfer: IFileTransfer;
    FBar: TUIProgress;
    FInfo, FState: TLabel;
    FSave, FClose: TUIButton;
    FTarget: String;
    FAborted, FSaved: Boolean;
    procedure DoSave(Sender: TObject);
    procedure DoCloseClick(Sender: TObject);
    procedure DoClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure DoCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure SaveNow;
  public
    constructor Create(AOwner: TComponent; ATransfer: IFileTransfer); reintroduce;
    destructor Destroy; override;
    procedure Detach; // must be called before the client is destroyed
    procedure Progress;
    procedure SetState(const AText: String);
    procedure Aborted;
    procedure Complete;
  end;

implementation

uses
  gui_util, language, client_object, dialogs_tc;

{ TGuiFileTransfer }

function TGuiFileTransfer.Form: TTransferForm;
begin
  Result := TTransferForm(GuiID);
end;

procedure TGuiFileTransfer.OnStartSending;
begin
  Form.SetState('');
end;

procedure TGuiFileTransfer.OnProgressSending;
begin
  Form.Progress;
end;

procedure TGuiFileTransfer.OnCancelSending;
begin
  Form.Aborted;
end;

procedure TGuiFileTransfer.OnCompleteSending;
begin
  Form.Complete;
end;

procedure TGuiFileTransfer.OnStartReceiving;
begin
  Form.SetState('');
end;

procedure TGuiFileTransfer.OnProgressReceiving;
begin
  Form.Progress;
end;

procedure TGuiFileTransfer.OnCancelReceiving;
begin
  Form.Aborted;
end;

procedure TGuiFileTransfer.OnCompleteReceiving;
begin
  Form.Complete;
end;

{ TTransferForm }

constructor TTransferForm.Create(AOwner: TComponent; ATransfer: IFileTransfer);
begin
  inherited CreateNew(AOwner);
  FTransfer := ATransfer;
  FTransfer.SetGuiID(Self);
  SetupForm(Self, 420, 184);
  BorderStyle := bsSingle;
  BorderIcons := [biSystemMenu, biMinimize];
  ShowInTaskBar := stAlways;
  OnClose := @DoClose;
  OnCloseQuery := @DoCloseQuery;
  FInfo := AddLabel(Self, '', 16, 14, 388);
  FInfo.Height := S(56);
  FInfo.WordWrap := False;
  FBar := TUIProgress.Create(Self);
  FBar.Parent := Self;
  FBar.SetBounds(S(16), S(78), S(388), S(8));
  FState := AddLabel(Self, '', 16, 98, 388, True);
  if not FTransfer.IsSender then begin
    FSave := AddButton(Self, BTN_SAVE_AS, 16, 134, 150, bkPrimary);
    FSave.OnClick := @DoSave;
    Caption := Format(DFT_FILE_SAVE_TITLE, [BuddyName(FTransfer.Buddy)]);
    SetState(DFT_STARTING);
  end
  else begin
    Caption := Format(DFT_FILE_OPEN_TITLE, [BuddyName(FTransfer.Buddy)]);
    if FTransfer.Buddy.MaySendText then
      SetState(DFT_STARTING)
    else
      SetState(DFT_WAITING);
  end;
  FClose := AddButton(Self, BTN_CANCEL, 294, 134, 110);
  FClose.OnClick := @DoCloseClick;
  ApplyTheme(Self);
  Progress;
end;

destructor TTransferForm.Destroy;
begin
  Detach;
  inherited Destroy;
end;

procedure TTransferForm.Detach;
begin
  if not Assigned(FTransfer) then exit;
  FTransfer.Client.RemoveFileTransfer(FTransfer);
  FTransfer := nil; // this will also tell the other side if not complete
end;

procedure TTransferForm.Progress;
var
  F: String;
  Part: Double;
begin
  if not Assigned(FTransfer) then exit;
  Part := FTransfer.BytesCompleted / FTransfer.FileSize;
  if FTransfer.IsSender then F := DFT_SEND else F := DFT_RECEIVE;
  FInfo.Caption := Format(F, [FTransfer.FileName, BuddyName(FTransfer.Buddy),
    Part * 100, FTransfer.BytesCompleted, FTransfer.FileSize]);
  FBar.Part := Part;
end;

procedure TTransferForm.SetState(const AText: String);
begin
  FState.Caption := AText;
end;

procedure TTransferForm.Aborted;
begin
  FAborted := True;
  SetState(DFT_ABORTED);
  FClose.Caption := BTN_CLOSE;
  if Assigned(FSave) then FSave.Enabled := False;
end;

procedure TTransferForm.Complete;
begin
  Progress;
  SetState(DFT_COMPLETE);
  FClose.Caption := BTN_CLOSE;
  if FTarget <> '' then SaveNow;
end;

procedure TTransferForm.SaveNow;
var
  E: String;
begin
  E := FTransfer.MoveReceivedFile(FTarget);
  if E = '' then begin
    FSaved := True;
    FSave.Enabled := False;
    SetState(DFT_COMPLETE + ': ' + FTarget);
  end
  else begin
    // no message box here, we might be inside a network event
    SetState(DFT_ERROR + ': ' + E);
    FTarget := '';
    FSave.Enabled := True;
  end;
end;

procedure TTransferForm.DoSave(Sender: TObject);
var
  D: TSaveDialog;
begin
  D := TSaveDialog.Create(nil);
  try
    D.Title := Caption;
    D.FileName := FTransfer.FileName;
    D.Options := D.Options + [ofOverwritePrompt, ofPathMustExist, ofDontAddToRecent];
    if not D.Execute or FAborted then exit;
    FTarget := D.FileName;
  finally
    D.Free;
  end;
  if FTransfer.IsComplete then
    SaveNow
  else begin
    SetState(FTarget);
    FSave.Enabled := False;
  end;
end;

procedure TTransferForm.DoCloseClick(Sender: TObject);
begin
  Close;
end;

procedure TTransferForm.DoCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  // received completely but not saved, it would be lost
  if Assigned(FTransfer) and not FTransfer.IsSender and FTransfer.IsComplete
  and not FSaved and not FAborted then
    CanClose := Ask(Caption, DFT_NOT_SAVED, BTN_YES, True);
end;

procedure TTransferForm.DoClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  CloseAction := caFree;
  Detach;
end;

end.
