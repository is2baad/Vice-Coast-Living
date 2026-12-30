; SPDX-FileCopyrightText: 2026 is2baad
; SPDX-License-Identifier: GPL-3.0-or-later
; VCL-Setup.exe. For one user, without administrator rights. Compiled by build.ps1, which gives Version and Source.
; The files of the mod are put in the game by VCL.exe itself (--install-mod): the same rules, copies and way back as in the application.
#ifndef Version
  #error Start build.ps1
#endif

[Setup]
AppId={{7C1B5E0A-52D3-4E0B-9C1E-3A6E6B0F7D21}
AppName=Vice Coast Living
AppVersion={#Version}
AppVerName=Vice Coast Living {#Version}
AppPublisher=is2baad
AppPublisherURL=https://github.com/is2baad/Vice-Coast-Living
AppCopyright=Copyright (C) 2026 is2baad. GNU GPL version 3 or later.
VersionInfoVersion={#Version}
VersionInfoCompany=is2baad
VersionInfoProductName=Vice Coast Living
VersionInfoDescription=VCL Desktop Setup
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\VCL
DisableDirPage=no
DisableProgramGroupPage=yes
DisableWelcomePage=no
DisableReadyPage=no
UsePreviousTasks=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
AppMutex=VCL-Desktop-Open
SetupMutex=VCL-Desktop-Setup
CloseApplications=no
SetupLogging=yes
ChangesAssociations=yes
UninstallDisplayName=Vice Coast Living
UninstallDisplayIcon={app}\VCL.exe
OutputDir={#Output}
OutputBaseFilename=VCL-Setup
SetupIconFile=..\src\VCL.Desktop\VCL.ico
Compression=lzma2/normal
SolidCompression=yes
LZMANumBlockThreads=1
TouchDate=2026-12-28
TouchTime=00:00
WizardStyle=modern dark hidebevels includetitlebar
WizardSizePercent=120
WizardBackImageFile=art\back.png
WizardBackColor=#180c2c
WizardImageFile=art\side.png
WizardSmallImageFile=art\small.png

[Messages]
WelcomeLabel1=Welcome to Vice Coast Living
WelcomeLabel2=Draw the home you want, then live in it in Vice City.%n%nThis installs VCL Desktop {#Version}, with VCL Studio inside. It can put VCL in your game too.%n%nNothing is downloaded, no administrator rights are needed, and everything can be undone.
FinishedHeadingLabel=Your keys are ready
ClickFinish=
SelectDirLabel3=VCL Desktop will be installed in this folder.

[Tasks]
Name: desktop; Description: "Put a VCL shortcut on the desktop"; Check: WantsDesktop
Name: files; Description: "Open .vcl project files with VCL Desktop"; Check: WantsDesktop

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{userprograms}\Vice Coast Living"; Filename: "{app}\VCL.exe"; Comment: "VCL Desktop"; Check: not ForTests
Name: "{userdesktop}\Vice Coast Living"; Filename: "{app}\VCL.exe"; Comment: "VCL Desktop"; Tasks: desktop

[Registry]
Root: HKCU; Subkey: "Software\Classes\.vcl"; Flags: uninsdeletekeyifempty; Tasks: files
Root: HKCU; Subkey: "Software\Classes\.vcl\OpenWithProgids"; ValueType: string; ValueName: "VCL.Project"; ValueData: ""; Flags: uninsdeletevalue uninsdeletekeyifempty; Tasks: files
Root: HKCU; Subkey: "Software\Classes\VCL.Project"; ValueType: string; ValueData: "Project of VCL Studio"; Flags: uninsdeletekey; Tasks: files
Root: HKCU; Subkey: "Software\Classes\VCL.Project\DefaultIcon"; ValueType: string; ValueData: "{app}\VCL.exe,0"; Tasks: files
Root: HKCU; Subkey: "Software\Classes\VCL.Project\shell\open\command"; ValueType: string; ValueData: """{app}\VCL.exe"" ""%1"""; Tasks: files

[Run]
Filename: "{app}\VCL.exe"; Description: "Open VCL Desktop"; Flags: nowait postinstall skipifsilent; Check: WantsDesktop

[Code]
const
  Saves = 'Your homes live inside your story saves. If you load a story and save it while VCL is not installed, that save can lose your homes for good.';
var
  ChecksPage: TOutputMsgWizardPage;
  WhatPage: TInputOptionWizardPage;
  GamePage: TInputDirWizardPage;
  Work: TOutputProgressWizardPage;
  Result1: String;
  GameDone: Boolean;

function HasVise(Folder: String): Boolean;
begin
  Result := (Folder <> '') and FileExists(AddBackslash(Folder) + 'scripts\lib\ui_kit.luau');
end;

function WebView2Version: String;
begin
  Result := '';
  if not RegQueryStringValue(HKLM32, 'SOFTWARE\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Result) then
    RegQueryStringValue(HKCU, 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Result);
  if Result = '0.0.0.0' then Result := '';
end;

{ The first folder with VISE, on the fixed disks: the top folders, and one level more in the usual places. It is proposed, never chosen. }
function LookIn(Root: String; Deeper: Boolean): String;
var
  F: TFindRec;
  Name: String;
begin
  Result := '';
  if not FindFirst(AddBackslash(Root) + '*', F) then Exit;
  try
    repeat
      if (F.Attributes and FILE_ATTRIBUTE_DIRECTORY = 0) or (F.Attributes and FILE_ATTRIBUTE_REPARSE_POINT <> 0) or (F.Name = '.') or (F.Name = '..') then Continue;
      Name := AddBackslash(Root) + F.Name;
      if HasVise(Name) then begin Result := Name; Exit; end;
      if Deeper and (Pos('|' + Lowercase(F.Name) + '|', '|games|jeux|program files|program files (x86)|steamlibrary|epic games|rockstar games|xboxgames|') > 0) then begin
        Result := LookIn(Name, False);
        if (Result = '') and DirExists(Name + '\steamapps\common') then Result := LookIn(Name + '\steamapps\common', False);
        if Result <> '' then Exit;
      end;
    until not FindNext(F);
  finally
    FindClose(F);
  end;
end;

function GetDriveType(Root: String): Cardinal; external 'GetDriveTypeW@kernel32.dll stdcall';

function FindGame: String;
var
  I: Integer;
  Root: String;
begin
  Result := GetEnv('VCL_DESKTOP_SEARCH');                     { for the tests: this folder and no disk }
  if Result <> '' then begin Result := LookIn(Result, True); Exit; end;
  for I := Ord('C') to Ord('Z') do begin
    Root := Chr(I) + ':\';
    if GetDriveType(Root) = 3 then Result := LookIn(Root, True);
    if Result <> '' then Exit;
  end;
end;

{ The tests leave the Start menu of the computer alone. }
function ForTests: Boolean;
begin
  Result := GetEnv('VCL_DESKTOP_TEST') = '1';
end;

{ Started by VCL Desktop itself (/update=1): it closed for this, so it is opened again at the end, whatever happened. }
function ForUpdate: Boolean;
begin
  Result := ExpandConstant('{param:update}') = '1';
end;

function WantsGame: Boolean;
begin
  if WizardSilent then Result := ExpandConstant('{param:game}') <> '' else Result := WhatPage.SelectedValueIndex <> 1;
end;
function WantsDesktop: Boolean;
begin
  Result := WizardSilent or (WhatPage.SelectedValueIndex <> 2);
end;
function GameFolder: String;
begin
  if WizardSilent then Result := ExpandConstant('{param:game}') else Result := RemoveBackslashUnlessRoot(Trim(GamePage.Values[0]));
end;

procedure InitializeWizard;
var
  Text, Found: String;
  Free, Total: Int64;
begin
  ChecksPage := CreateOutputMsgPage(wpWelcome, 'Your computer', 'What VCL needs, and what is there.', '');
  Found := FindGame;
  Text := 'For the Studio' + #13#10;
  if WebView2Version <> '' then Text := Text + '    WebView2, a part of Windows: found, version ' + WebView2Version + '.'
  else Text := Text + '    WebView2, a part of Windows: NOT FOUND. Microsoft''s page: developer.microsoft.com/microsoft-edge/webview2';
  if GetSpaceOnDisk64(ExpandConstant('{localappdata}'), Free, Total) and (Free < Int64(700) * 1024 * 1024) then Text := Text + #13#10 + '    Room on the disk: LOW. VCL Desktop needs about 150 MB, and your copies some more.';
  Text := Text + #13#10#13#10 + 'To play with VCL in the game' + #13#10 + '    Your own copy of the game.' + #13#10;
  if Found <> '' then Text := Text + '    VISE 0.9.7 or later: VISE found in ' + Found + '.'
  else Text := Text + '    VISE 0.9.7 or later: NOT FOUND in the usual places. VCL Desktop can install it for you, from its official page.';
  Text := Text + #13#10#13#10 + '.NET is inside VCL Desktop, and Python is not needed.' + #13#10#13#10 + 'You can go on if something is missing: the page "Requirements" of VCL Desktop has the links.';
  ChecksPage.MsgLabel.Caption := Text;
  ChecksPage.MsgLabel.AutoSize := True;

  WhatPage := CreateInputOptionPage(ChecksPage.ID, 'What do you want to install?', 'It can be changed later, from VCL Desktop.', '', True, False);
  WhatPage.Add('Complete: VCL Desktop, the Studio, and VCL in my game');
  WhatPage.Add('VCL Desktop and the Studio only');
  WhatPage.Add('VCL in my game only (no shortcut on the desktop)');
  if Found <> '' then WhatPage.SelectedValueIndex := 0 else WhatPage.SelectedValueIndex := 1;

  GamePage := CreateInputDirPage(WhatPage.ID, 'Where is your game?', 'The folder that holds the "scripts" folder of VISE.', 'Close the game before you go on. If VCL is already there, that version is copied first, and can come back.', False, '');
  GamePage.Add('');
  if WizardSilent and (GameFolder <> '') then Found := GameFolder;   { the page is checked even when nobody sees it }
  GamePage.Values[0] := Found;
  Work := CreateOutputProgressPage('VCL in your game', 'The files are checked, copied, and checked again.');
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = GamePage.ID) and not WantsGame;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = GamePage.ID) and not WizardSilent and not HasVise(GameFolder) then begin   { silent: VCL.exe refuses the folder, and the exit code says it }
    SuppressibleMsgBox('VISE was not found in this folder. Choose the folder that holds the "scripts" folder of VISE. If VISE is not installed yet, go back and choose "VCL Desktop and the Studio only": VCL Desktop can then install the official VISE, and VCL after it.', mbError, MB_OK, IDOK);
    Result := False;
  end;
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo, MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := MemoDirInfo + NewLine;
  if WantsGame then Result := Result + NewLine + 'VCL {#Version} in the game:' + NewLine + Space + GameFolder + NewLine;
  if MemoTasksInfo <> '' then Result := Result + NewLine + MemoTasksInfo;
end;

{ One question to VCL.exe. Lines[0] is "ok" or "error"; the rest is what it says. }
function Ask(Params: String; var Lines: TArrayOfString): Boolean;
var
  Code: Integer;
  Answer: String;
begin
  Answer := ExpandConstant('{tmp}\answer.txt');
  DeleteFile(Answer);
  SetArrayLength(Lines, 0);
  Result := Exec(ExpandConstant('{app}\VCL.exe'), Params + ' --answer "' + Answer + '"', '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
  LoadStringsFromFile(Answer, Lines);
  Log('VCL.exe ' + Params + ': ' + IntToStr(Code));
end;
function Rest(Lines: TArrayOfString; From: Integer): String;
var
  I: Integer;
begin
  Result := '';
  for I := From to GetArrayLength(Lines) - 1 do if Lines[I] <> '' then Result := Result + Lines[I] + #13#10;
  Result := Trim(Result);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Lines: TArrayOfString;
begin
  if (CurStep <> ssPostInstall) or not WantsGame then Exit;
  Work.SetText('Putting VCL in the game', GameFolder);
  Work.SetProgress(1, 3);
  Work.Show;
  try
    GameDone := Ask('--install-mod "' + GameFolder + '"', Lines);
    Work.SetProgress(3, 3);
  finally
    Work.Hide;
  end;
  if GameDone then begin Result1 := 'VCL {#Version} is in your game. Start the game the way you always do: the VCL app in the story shows the first steps.'; if Rest(Lines, 3) <> '' then Result1 := Result1 + #13#10#13#10 + Rest(Lines, 3); end
  else begin
    Result1 := 'VCL Desktop is installed, but VCL could not be put in the game:' + #13#10 + Rest(Lines, 1) + #13#10#13#10 + 'You can try again from the home page of VCL Desktop.';
    Log(Result1);
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpFinished then begin
    if Result1 = '' then Result1 := 'VCL Desktop is installed. The Studio is ready, with homes to begin from.';
    if not WantsGame then Result1 := Result1 + ' When you want to live in what you draw, link your game from the home page.';
    WizardForm.FinishedLabel.Caption := Result1;
  end;
end;

function GetCustomSetupExitCode: Integer;
begin
  if WizardSilent and WantsGame and not GameDone then Result := 10 else Result := 0;
end;

procedure DeinitializeSetup;
var
  Code: Integer;
  Program1: String;
begin
  if not ForUpdate then Exit;
  Program1 := AddBackslash(ExpandConstant('{param:dir}')) + 'VCL.exe';
  if FileExists(Program1) then Exec(Program1, '', '', SW_SHOWNORMAL, ewNoWait, Code);
end;

{ ---- removal ---- }

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Lines: TArrayOfString;
  Game, Data: String;
begin
  if UninstallSilent then Exit;                               { silent: the program only; the game and the data of the player stay }
  if CurUninstallStep = usUninstall then begin
    if Ask('--where', Lines) and (GetArrayLength(Lines) > 2) and (Lines[1] <> '') and (Lines[2] <> '') then begin
      Game := Lines[1];
      if SuppressibleMsgBox('VCL ' + Lines[2] + ' is also in your game:' + #13#10 + Game + #13#10#13#10 + 'Remove it from the game too?' + #13#10#13#10 + Saves + ' Copy the folder of your saves first. "No" leaves the game as it is.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
        if Ask('--remove-mod "' + Game + '"', Lines) then SuppressibleMsgBox('VCL is out of the game. A copy of what it kept is in the folder of the game, in "' + Lines[1] + '".', mbInformation, MB_OK, IDOK)
        else SuppressibleMsgBox('VCL could not be removed from the game:' + #13#10 + Rest(Lines, 1), mbError, MB_OK, IDOK);
    end;
  end;
  if CurUninstallStep = usPostUninstall then begin
    Data := GetEnv('VCL_DESKTOP_DATA');                       { the tests have theirs }
    if Data = '' then Data := ExpandConstant('{localappdata}\VCL Desktop');
    if DirExists(Data) then
      if SuppressibleMsgBox('Delete your projects, your settings and your copies too?' + #13#10 + Data + #13#10#13#10 + 'This cannot be undone. "No" keeps them for another time.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2, IDNO) = IDYES then
        if not DelTree(Data, True, True, True) then SuppressibleMsgBox('Some of these files are in use and were left.', mbInformation, MB_OK, IDOK);
  end;
end;
