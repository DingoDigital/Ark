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
Source: "{#Root}\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\Ark"; Filename: "{app}\ark.exe"

[Run]
Filename: "{app}\ark.exe"; Flags: nowait

[Code]
{ An Ark that's updating itself is just closing: give it a moment. }
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  I: Integer;
  F: TFileStream;
  Free: Boolean;
begin
  Result := '';
  if not WizardSilent then Exit;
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
    Sleep(250);
  end;
end;
