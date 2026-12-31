; Ark for Windows as one file: puts it in place for this person only (no admin),
; in the Start menu, and opens it. Ark updates itself by running the newer one
; with /SILENT. What Ark keeps lies elsewhere and is never touched, also not when
; it's uninstalled. Built in .github/workflows/build.yml.
[Setup]
AppId={{6E0B4C1D-3B0A-4C57-9C1E-5A7D2F1B8A42}
AppName=Ark
AppVersion={#Version}
AppVerName=Ark {#Version}
AppPublisher=Dingo Digital
VersionInfoVersion={#Version}
DefaultDirName={autopf}\Ark
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=yes
DisableFinishedPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
SetupIconFile={#Root}\icons\app.ico
UninstallDisplayIcon={app}\ark.exe
CloseApplications=force
RestartApplications=no
OutputDir={#Root}\dist-apps
OutputBaseFilename=Ark-Windows

[InstallDelete]
; Files a newer Ark no longer has.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Root}\build\setup-back.bmp"; Flags: dontcopy noencryption
Source: "{#Root}\build\setup-boat.bmp"; Flags: dontcopy noencryption
Source: "{#Root}\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\Ark"; Filename: "{app}\ark.exe"

[Run]
Filename: "{app}\ark.exe"; Flags: nowait

[Code]
{ Ark's own window instead of Windows' grey one: the boat sails along the line
  while the files go in. Nothing to choose, so nothing to press. The pictures are
  tool/setup-*.png; the numbers here are the places in them. }
const
  Paper = $F9EDF1;
  Ink = $A35870;
  Quiet = $785A64;

var
  Boat: TBitmapImage;
  Done: TPanel;
  Said: TLabel;

function RoundCorners(Wnd: HWND; What: Integer; var How: Integer; Size: Integer): Integer;
external 'DwmSetWindowAttribute@dwmapi.dll stdcall delayload setuponly';

function Picture(Name: String; X, Y, W, H: Integer): TBitmapImage;
begin
  ExtractTemporaryFile(Name);
  Result := TBitmapImage.Create(WizardForm);
  Result.Parent := WizardForm;
  Result.SetBounds(ScaleX(X), ScaleY(Y), ScaleX(W), ScaleY(H));
  Result.Stretch := True;
  Result.Bitmap.LoadFromFile(ExpandConstant('{tmp}\' + Name));
end;

function Words(Text: String; Y, Size, Colour: Integer): TLabel;
begin
  Result := TLabel.Create(WizardForm);
  Result.Parent := WizardForm;
  Result.AutoSize := True;
  Result.Transparent := True;
  Result.Left := ScaleX(31);
  Result.Top := ScaleY(Y);
  Result.Font.Name := 'Segoe UI';
  Result.Font.Size := Size;
  Result.Font.Color := Colour;
  Result.Caption := Text;
end;

{ Out of sight, not hidden: an update presses the buttons by itself, and gives
  up when they aren't there. }
procedure Away(What: TControl);
begin
  What.Left := -ScaleX(3000);
end;

procedure InitializeWizard;
var
  I, Two: Integer;
begin
  with WizardForm do begin
    BorderStyle := bsNone;
    ClientWidth := ScaleX(460);
    ClientHeight := ScaleY(340);
    Color := Paper;
    for I := 0 to ControlCount - 1 do Away(Controls[I]);
    Position := poScreenCenter;
  end;
  Picture('setup-back.bmp', 0, 0, 460, 340);
  if WizardSilent then
    Said := Words('Bringing Ark up to date', 244, 12, Ink)
  else
    Said := Words('Making a place for your notes', 244, 12, Ink);
  Words('Ark opens by itself in a moment. ', 265, 9, Quiet);
  Done := TPanel.Create(WizardForm);
  Done.Parent := WizardForm;
  Done.BevelOuter := bvNone;
  Done.ParentBackground := False;
  Done.Color := Ink;
  Done.SetBounds(ScaleX(30), ScaleY(308), 0, ScaleY(6));
  Boat := Picture('setup-boat.bmp', 26, 283, 36, 24);
  Two := 2;
  try
    RoundCorners(WizardForm.Handle, 33, Two, 4);
  except
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
var
  I: Integer;
begin
  { The wizard can put its buttons back with a page. }
  with WizardForm do
    for I := 0 to ControlCount - 1 do
      if (Controls[I] is TNewButton) or (Controls[I] is TNewNotebook) or (Controls[I] is TBevel) then Away(Controls[I]);
  { Opened by hand, it would wait at a page with nothing to choose: BM_CLICK, for
    once the window is up. }
  if (CurPageID = wpReady) and not WizardSilent then PostMessage(WizardForm.NextButton.Handle, $F5, 0, 0);
end;

procedure CurInstallProgressChanged(CurProgress, MaxProgress: Integer);
var
  At: Integer;
begin
  if MaxProgress <= 0 then Exit;
  At := Round(ScaleX(400) * (CurProgress / MaxProgress));
  Done.Width := At;
  At := ScaleX(26) + Round(ScaleX(372) * (CurProgress / MaxProgress));
  if At <> Boat.Left then Boat.Left := At;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then Said.Caption := 'Opening Ark';
end;

{ An Ark that's updating itself is just closing: give it a moment. Opened by hand,
  this closes it, the way its own X does: Windows would ask, on a page that
  isn't there. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  I, Code: Integer;
  Ark: HWND;
  F: TFileStream;
  Free: Boolean;
begin
  Result := '';
  for I := 1 to 80 do begin
    Free := True;
    if FileExists(ExpandConstant('{app}\ark.exe')) then
      try
        F := TFileStream.Create(ExpandConstant('{app}\ark.exe'), fmOpenReadWrite or fmShareExclusive);
        F.Free;
      except
        Free := False;
      end;
    if Free then Exit;
    if not WizardSilent then begin
      Ark := FindWindowByWindowName('Ark');
      if (I mod 8 = 1) and (Ark <> 0) then PostMessage(Ark, $10, 0, 0);
      if I = 40 then Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM ark.exe', '', SW_HIDE, ewWaitUntilTerminated, Code);
    end;
    Sleep(250);
  end;
end;
