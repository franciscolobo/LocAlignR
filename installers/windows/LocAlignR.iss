; Compile with Inno Setup 6.3+ or 7. No PowerShell required.
; Production build. Set Development to 1 for isolated development testing.
#define Development 0
#define ForcePrivateConda 0
#define AppVersion "0.4.0"
#if ForcePrivateConda && !Development
  #error ForcePrivateConda is only for development builds.
#endif
#if Development
  #define AppTitle "LocAlignR (Upstream Download Test)"
  #define AppFolder "LocAlignR-upstream-test"
  #define AppIdentifier "LocAlignR-Windows-Upstream-Test"
  #define OutputName "LocAlignR-0.4.0-Windows-x86_64-Setup-upstream-test"
#else
  #define AppTitle "LocAlignR"
  #define AppFolder "LocAlignR"
  #define AppIdentifier "LocAlignR-Windows"
  #define OutputName "LocAlignR-0.4.0-Windows-x86_64-Setup"
#endif
[Setup]
AppId={#AppIdentifier}
AppName={#AppTitle}
AppVersion={#AppVersion}
DefaultDirName={localappdata}\{#AppFolder}
DefaultGroupName={#AppTitle}
PrivilegesRequired=lowest
SetupMutex=LocAlignR-Windows-Installer
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.17763
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableWelcomePage=no
OutputDir=output
OutputBaseFilename={#OutputName}
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
SetupLogging=yes
UninstallLogging=yes
CloseApplications=no
[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked
[Files]
Source: "provision_taxonomy.R"; Flags: dontcopy
Source: "install_duckdb.R"; Flags: dontcopy
Source: "check_install.R"; Flags: dontcopy
Source: "install_engines.R"; Flags: dontcopy
Source: "launch.R"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{group}\{#AppTitle}"; Filename: "{cmd}"; Parameters: "/D /C """"{app}\launch.cmd"""""; WorkingDir: "{app}"
Name: "{userdesktop}\{#AppTitle}"; Filename: "{cmd}"; Parameters: "/D /C """"{app}\launch.cmd"""""; WorkingDir: "{app}"; Tasks: desktopicon
[Run]
Filename: "{cmd}"; Parameters: "/D /C """"{app}\launch.cmd"""""; Description: "Launch LocAlignR"; Flags: postinstall nowait skipifsilent unchecked
[UninstallDelete]
Type: files; Name: "{app}\launch.cmd"
Type: dirifempty; Name: "{app}\envs"
[Code]
const
  MFURL = 'https://github.com/conda-forge/miniforge/releases/download/25.3.1-0/Miniforge3-25.3.1-0-Windows-x86_64.exe';
  MFSHA = 'b7706a307b005fc397b70a244de19129100906928abccd5592580eb8296fb240';
  BLASTURL = 'https://ftp.ncbi.nlm.nih.gov/blast/executables/blast+/2.17.0/ncbi-blast-2.17.0+-x64-win64.tar.gz';
  BLASTSHA = 'ccde8788641e8f4137536aaadedfeac2f3599dbbc6166e701b5d89d19fa79038';
  DIAMONDURL = 'https://github.com/bbuchfink/diamond/releases/download/v2.2.8/diamond-windows.zip';
  DIAMONDSHA = '8035ece14562e13576da6e9583c74ab1aaff9d0c96086d93ab337e95cd288ce1';
  DUCKURL = 'https://cran.r-project.org/bin/windows/contrib/4.5/duckdb_2.0.1.zip';
  DUCKSHA = '01d190b3f61595b8ca6481a0f2dfd9c000d346b860a60cccebf3100771a6ee59';
var
  CondaExe, EnvPrefix: String;
  DBPage: TInputDirWizardPage;
  DownloadPage: TDownloadWizardPage;
  Prepared: Boolean;
  ProgressPage: TOutputMarqueeProgressWizardPage;
  CurrentStage: String;
  ProgressVisible: Boolean;
  RemovePrivateConda: Boolean;
  DiamondLog: String;
  DiamondLogFailed: Boolean;

function Q(const S: String): String;
begin
  Result := '"' + S + '"';
end;

procedure CommandOutput(const S: String; const Error, FirstLine: Boolean);
var Line: String;
begin
  { Retain full output in the setup or uninstall log. }
  Log(S);
  if DiamondLog <> '' then
    if not SaveStringToFile(DiamondLog, AnsiString(S + #13#10), True) then
      DiamondLogFailed := True;
  if ProgressVisible then begin
    Line := Trim(S);
    if Line <> '' then begin
      if Length(Line) > 100 then Line := Copy(Line, 1, 97) + '...';
      ProgressPage.SetText(CurrentStage, Line);
    end;
  end;
end;

procedure RunChecked(const Exe, Args, WorkDir: String);
var RC: Integer;
begin
  Log('Executing: ' + Exe + ' ' + Args);
  { The page is created only by InitializeWizard, not by the uninstaller. }
  ProgressVisible := False;
  if not IsUninstaller then begin
    if not WizardSilent then begin
      ProgressPage.SetText(CurrentStage, 'Running ' + ExtractFileName(Exe) + '...');
      ProgressPage.Show;
      ProgressVisible := True;
    end;
  end;
  try
    if ProgressVisible then ProgressPage.Animate;
    if not ExecAndLogOutput(Exe, Args, WorkDir, SW_HIDE,
      ewWaitUntilTerminated, RC, @CommandOutput) then
      RaiseException('Cannot start ' + Exe + ': ' + SysErrorMessage(RC));
    if RC <> 0 then
      RaiseException(Exe + ' exited with code ' + IntToStr(RC) + '. See the installation log for details.');
  finally
    if ProgressVisible then begin
      ProgressVisible := False;
      ProgressPage.Hide;
    end;
  end;
end;

procedure SetStage(const S: String);
begin
  CurrentStage := S;
  WizardForm.PreparingLabel.Caption := S + #13#10 + #13#10 +
    'This step may take several minutes.';
  Log(S);
end;

procedure RunEnv(const Args: String);
begin
  RunChecked(CondaExe, 'run --prefix ' + Q(EnvPrefix) + ' --no-capture-output ' + Args, ExpandConstant('{app}'));
end;

{ Give the Swiss-Prot v5 writer sufficient initial LMDB capacity to avoid
  repeated mapping growth during finalization. Scope the setting to this
  installer child invocation; never change the user's environment or registry. }
function SetProcessEnvironment(const Name, Value: String): BOOL;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';
function RemoveProcessEnvironment(const Name: String; NullValue: NativeInt): BOOL;
  external 'SetEnvironmentVariableW@kernel32.dll stdcall';

procedure RunBlastIndex(const Args: String);
var Previous: String;
    Restored: Boolean;
begin
  Previous := GetEnv('BLASTDB_LMDB_MAP_SIZE');
  if not SetProcessEnvironment('BLASTDB_LMDB_MAP_SIZE', '536870912') then
    RaiseException('Cannot set the process-local BLAST LMDB map size.');
  try
    Log('Swiss-Prot BLAST indexing: initial LMDB map size = 536870912 bytes (512 MiB).');
    RunEnv(Args);
  finally
    if Previous = '' then
      Restored := RemoveProcessEnvironment('BLASTDB_LMDB_MAP_SIZE', 0)
    else
      Restored := SetProcessEnvironment('BLASTDB_LMDB_MAP_SIZE', Previous);
    if not Restored then
      RaiseException('Cannot restore the installer process BLAST environment.');
  end;
end;

function ExistingConda(): String;
var P: String;
begin
  Result := '';
  P := GetEnv('CONDA_EXE');
  if FileExists(P) then begin Result := P; Exit; end;
  P := ExpandConstant('{commonappdata}\anaconda3\Scripts\conda.exe');
  if FileExists(P) then begin Result := P; Exit; end;
  P := GetEnv('USERPROFILE') + '\miniforge3\Scripts\conda.exe';
  if FileExists(P) then begin Result := P; Exit; end;
  P := GetEnv('USERPROFILE') + '\miniconda3\Scripts\conda.exe';
  if FileExists(P) then begin Result := P; Exit; end;
  P := GetEnv('USERPROFILE') + '\anaconda3\Scripts\conda.exe';
  if FileExists(P) then begin Result := P; Exit; end;
end;

procedure InitializeWizard();
begin
  DBPage := CreateInputDirPage(wpSelectTasks, 'Database location',
    'Choose a folder for the required taxonomy-aware Swiss-Prot database',
    'Swiss-Prot is installed automatically for both engines. Existing custom databases are preserved.', False, '');
  DBPage.Add('');
  DBPage.Values[0] := ExpandConstant('{localappdata}\{#AppFolder}-databases');
  ProgressPage := CreateOutputMarqueeProgressPage('Installing LocAlignR',
    'The progress bar indicates activity. The latest command output is shown below.');
  DownloadPage := CreateDownloadPage('Downloading files', 'Please wait while the requested files are downloaded.', nil);
end;


procedure Fetch(const URL, Name, Hash: String);
begin
  DownloadPage.Clear;
  DownloadPage.Add(URL, Name, Hash);
  DownloadPage.Show;
  try
    DownloadPage.Download;
  finally
    DownloadPage.Hide;
  end;
end;

procedure EnsureConda();
var Root: String;
begin
  Root := ExpandConstant('{app}\miniforge3');
  CondaExe := Root + '\Scripts\conda.exe';
  if FileExists(CondaExe) then Exit;
#if ForcePrivateConda
  Log('Development test: ignoring external Conda installations.');
#else
  CondaExe := ExistingConda();
  if CondaExe <> '' then Exit;
#endif
  if DirExists(Root) then RaiseException('Incomplete Miniforge directory: ' + Root);
  Fetch(MFURL, 'miniforge-bootstrap.exe', MFSHA);
  { NSIS /D must be last and unquoted, even when the path contains spaces. }
  SetStage('Installing Miniforge...');
  RunChecked(ExpandConstant('{tmp}\miniforge-bootstrap.exe'),
    '/InstallationType=JustMe /RegisterPython=0 /AddToPath=0 /S /D=' + Root, ExpandConstant('{tmp}'));
  CondaExe := Root + '\Scripts\conda.exe';
  if not FileExists(CondaExe) then RaiseException('Miniforge did not create conda.exe');
  if not SaveStringToFile(ExpandConstant('{app}\miniforge-owned.txt'),
    'LocAlignR private Miniforge v1', False) then
    RaiseException('Cannot record Miniforge ownership.');
end;

procedure InstallEnvironment();
var A, Channels, Packages: String;
    Legacy: TFindRec;
begin
  Channels := ' --override-channels --strict-channel-priority -c conda-forge -c bioconda -c franciscolobo';
  Packages := ' franciscolobo::r-localignr-windows={#AppVersion} r-base=4.5 r-dbi r-jsonlite r-yaml r-openxlsx vc14_runtime ucrt';
  if FindFirst(EnvPrefix + '\conda-meta\r-localignr-*.json', Legacy) then begin
    try
      repeat
        if Pos('r-localignr-windows-', Legacy.Name) <> 1 then
          RaiseException('This is an older Conda-managed LocAlignR environment. Use a fresh installation directory.');
      until not FindNext(Legacy);
    finally
      FindClose(Legacy);
    end;
  end;
  if FindFirst(EnvPrefix + '\conda-meta\r-duckdb-*.json', Legacy) then begin
    FindClose(Legacy);
    RaiseException('Conda-managed DuckDB detected. Remove r-duckdb from the dedicated runtime or use a fresh installation directory.');
  end;
  if FindFirst(EnvPrefix + '\conda-meta\blast-*.json', Legacy) then begin
    FindClose(Legacy);
    RaiseException('Conda-managed BLAST detected. Use a fresh installation directory.');
  end;
  if FindFirst(EnvPrefix + '\conda-meta\diamond-*.json', Legacy) then begin
    FindClose(Legacy);
    RaiseException('Conda-managed DIAMOND detected. Use a fresh installation directory.');
  end;
  if FileExists(EnvPrefix + '\conda-meta\history') then A := 'install'
  else begin
    if DirExists(EnvPrefix) then RaiseException('Incomplete environment: ' + EnvPrefix);
    A := 'create';
  end;
  SetStage('Installing LocAlignR and R dependencies...');
  RunChecked(CondaExe, A + ' --prefix ' + Q(EnvPrefix) + ' --yes' + Channels + Packages, ExpandConstant('{app}'));
  if not SaveStringToFile(ExpandConstant('{app}\runtime-owned.txt'),
    'LocAlignR runtime v1', False) then
    RaiseException('Cannot record runtime ownership.');
end;

procedure InstallDuckDB();
var Helper, Marker, Archive: String;
begin
  Helper := ExpandConstant('{tmp}\install_duckdb.R');
  Marker := ExpandConstant('{tmp}\duckdb-ready.txt');
  Archive := ExpandConstant('{tmp}\duckdb_2.0.1.zip');
  if FileExists(Marker) then
    if not DeleteFile(Marker) then RaiseException('Cannot clear DuckDB validation marker');
  SetStage('Checking for the pinned CRAN DuckDB binary...');
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' probe ' + Q(Marker));
  if FileExists(Marker) then begin
    Log('Reusing validated DuckDB 2.0.1.');
    Exit;
  end;
  SetStage('Downloading checksum-pinned DuckDB 2.0.1 from CRAN...');
  Fetch(DUCKURL, 'duckdb_2.0.1.zip', DUCKSHA);
  SetStage('Installing DuckDB in the dedicated R library...');
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' install ' + Q(Archive));
  { A fresh R process validates the installed DLL and SQL operations. }
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' validate');
end;

procedure InstallEngines();
var TarExe, BlastDir, DiamondDir: String;
begin
  TarExe := ExpandConstant('{sys}\tar.exe');
  if not FileExists(TarExe) then RaiseException('Windows tar.exe is required.');
  SetStage('Downloading official BLAST+ 2.17.0 from NCBI...');
  Fetch(BLASTURL, 'blast-upstream.tar.gz', BLASTSHA);
  SetStage('Downloading official DIAMOND 2.2.8 from GitHub...');
  Fetch(DIAMONDURL, 'diamond-upstream.zip', DIAMONDSHA);
  BlastDir := ExpandConstant('{tmp}\blast-upstream');
  DiamondDir := ExpandConstant('{tmp}\diamond-upstream');
  if DirExists(BlastDir) then
    if not DelTree(BlastDir, True, True, True) then RaiseException('Cannot clear temporary BLAST extraction directory.');
  if DirExists(DiamondDir) then
    if not DelTree(DiamondDir, True, True, True) then RaiseException('Cannot clear temporary DIAMOND extraction directory.');
  if not ForceDirectories(BlastDir) or not ForceDirectories(DiamondDir) then
    RaiseException('Cannot create engine extraction directories.');
  SetStage('Extracting checksum-verified alignment engines...');
  RunChecked(TarExe, '-xf ' + Q(ExpandConstant('{tmp}\blast-upstream.tar.gz')) + ' -C ' + Q(BlastDir), BlastDir);
  RunChecked(TarExe, '-xf ' + Q(ExpandConstant('{tmp}\diamond-upstream.zip')) + ' -C ' + Q(DiamondDir), DiamondDir);
  SetStage('Installing official alignment executables...');
  RunEnv('Rscript --vanilla ' + Q(ExpandConstant('{tmp}\install_engines.R')) + ' ' + Q(BlastDir) + ' ' + Q(DiamondDir));
  SetStage('Validating the LocAlignR environment and alignment engines...');
  RunEnv('Rscript --vanilla ' + Q(ExpandConstant('{tmp}\check_install.R')) + ' {#AppVersion}');
end;

procedure SaveLauncher();
var B, P: String;
begin
  P := CondaExe;
  StringChangeEx(P, '%', '%%', True);
  B := '@echo off' + #13#10 + 'setlocal DisableDelayedExpansion' + #13#10 +
    'title LocAlignR' + #13#10 + 'cd /d "%~dp0"' + #13#10 +
    Q(P) + ' run --prefix "%~dp0envs\localignr" --no-capture-output Rscript --vanilla "%~dp0launch.R"' + #13#10 +
    'if errorlevel 1 pause' + #13#10;
  if not SaveStringToFile(ExpandConstant('{app}\launch.cmd'), B, False) then RaiseException('Cannot write launcher');
  if not SaveStringToFile(ExpandConstant('{app}\conda-path.txt'), CondaExe, False) then RaiseException('Cannot save Conda location');
end;

procedure InstallDatabases();
var Parent, Helper, Plan, State, Archive, DownloadPlan, LogPath: String;
    L: TArrayOfString;
begin
  Parent := RemoveBackslashUnlessRoot(ExpandFileName(DBPage.Values[0]));
  if Pos(Lowercase(AddBackslash(ExpandConstant('{app}'))), Lowercase(AddBackslash(Parent))) = 1 then
    RaiseException('Choose a database directory outside the application installation folder.');
  if not ForceDirectories(Parent) then RaiseException('Cannot create database parent: ' + Parent);
  Helper := ExpandConstant('{tmp}\provision_taxonomy.R');
  DownloadPlan := ExpandConstant('{tmp}\taxonomy-download-plan.txt');
  Plan := ExpandConstant('{tmp}\taxonomy-index-plan.txt');
  State := ExpandConstant('{tmp}\taxonomy-state.rds');
  LogPath := ExpandConstant('{tmp}\diamond-index.log');
  SetStage('Reading the curated database manifest...');
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' plan ' + Q(DownloadPlan));
  if not LoadStringsFromFile(DownloadPlan, L) then RaiseException('Cannot read taxonomy download plan');
  if GetArrayLength(L) <> 3 then RaiseException('Invalid taxonomy download plan');
  SetStage('Downloading checksum-verified Swiss-Prot...');
  Fetch(L[0], L[1], L[2]);
  Archive := ExpandConstant('{tmp}\') + L[1];
  SetStage('Preparing Swiss-Prot sequences and NCBI taxonomy mappings...');
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' prepare ' + Q(Parent) + ' ' + Q(Archive) + ' ' + Q(State) + ' ' + Q(Plan));
  if not LoadStringsFromFile(Plan, L) then RaiseException('Cannot read taxonomy index plan');
  if GetArrayLength(L) <> 7 then RaiseException('Invalid taxonomy index plan');
  { Direct native calls; BLAST alone receives an initial LMDB map size. }
  SetStage('Formatting Swiss-Prot for BLAST (taxonomy-aware)...');
  RunBlastIndex('makeblastdb -in ' + Q(L[0]) + ' -dbtype prot -out ' + Q(L[1]) + ' -title ' + Q(L[2]) + ' -parse_seqids -blastdb_version 5 -taxid_map ' + Q(L[3]));
  SetStage('Formatting Swiss-Prot for DIAMOND (taxonomy-aware)...');
  if FileExists(LogPath) then
    if not DeleteFile(LogPath) then RaiseException('Cannot clear DIAMOND validation log');
  DiamondLog := LogPath;
  DiamondLogFailed := False;
  try
    RunEnv('diamond makedb --in ' + Q(L[0]) + ' --db ' + Q(L[1]) + ' --no-parse-seqids --taxonmap ' + Q(L[4]) + ' --taxonnodes ' + Q(L[5]) + ' --taxonnames ' + Q(L[6]));
  finally
    DiamondLog := '';
  end;
  if DiamondLogFailed or not FileExists(LogPath) then RaiseException('Cannot capture DIAMOND taxonomy validation log');
  SetStage('Validating both database indexes...');
  RunEnv('blastdbcmd -db ' + Q(L[1]) + ' -info');
  RunEnv('diamond dbinfo --db ' + Q(L[1] + '.dmnd'));
  SetStage('Validating taxonomy, building composition and registering both databases...');
  RunEnv('Rscript --vanilla ' + Q(Helper) + ' finish ' + Q(State) + ' ' + Q(LogPath));
  DeleteFile(Archive);
  Log('PASS: mandatory taxonomy-aware Swiss-Prot provisioning completed for both engines');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := ''; NeedsRestart := False;
  if Prepared then Exit;
  try
    if not ForceDirectories(ExpandConstant('{app}')) then RaiseException('Cannot create application directory');
    EnvPrefix := ExpandConstant('{app}\envs\localignr');
    ExtractTemporaryFile('provision_taxonomy.R');
    ExtractTemporaryFile('install_duckdb.R');
    ExtractTemporaryFile('check_install.R');
    ExtractTemporaryFile('install_engines.R');
    SetStage('Checking for Conda or Miniforge...');
    EnsureConda();
    InstallEnvironment();
    InstallDuckDB();
    InstallEngines();
    SetStage('Creating the LocAlignR launcher...');
    SaveLauncher();
    InstallDatabases();
    Prepared := True;
  except
    Result := GetExceptionMessage;
    Log(Result);
  end;
end;

// Remove only the dedicated runtime. Never recursively delete the application directory.
function OwnershipMatches(const Name, Expected: String): Boolean;
var A: AnsiString;
begin
  Result := False;
  if LoadStringFromFile(ExpandConstant('{app}\') + Name, A) then
    Result := Trim(String(A)) = Expected;
end;

function InitializeUninstall(): Boolean;
var P, Root: String;
begin
  Result := True;
  RemovePrivateConda := False;
  P := ExpandConstant('{app}\envs\localignr');
  if DirExists(P) and not OwnershipMatches('runtime-owned.txt', 'LocAlignR runtime v1') then begin
    Log('Uninstall refused: runtime ownership marker missing.');
    if not UninstallSilent then
      MsgBox('Cannot verify ownership of the runtime. Reinstall this revision before uninstalling.', mbError, MB_OK);
    Result := False;
    Exit;
  end;
  Root := ExpandConstant('{app}\miniforge3');
  if DirExists(Root) and OwnershipMatches('miniforge-owned.txt', 'LocAlignR private Miniforge v1') then begin
    if not UninstallSilent then
      RemovePrivateConda := MsgBox('Also remove the private Miniforge installation?' + #13#10 +
        Root + #13#10 + #13#10 +
        'Choose No if you use it for other software. External Conda installations and databases are not removed.',
        mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var A: AnsiString; P, Root, U: String;
    RC: Integer;
    RuntimeRemoved: Boolean;
begin
  if CurUninstallStep <> usUninstall then Exit;
  P := ExpandConstant('{app}\envs\localignr');
  Root := ExpandConstant('{app}\miniforge3');
  RuntimeRemoved := not DirExists(P);
  if not RuntimeRemoved then begin
    try
      if not OwnershipMatches('runtime-owned.txt', 'LocAlignR runtime v1') then
        RaiseException('Runtime ownership marker missing.');
      if FileExists(P + '\conda-meta\history') then begin
        if not LoadStringFromFile(ExpandConstant('{app}\conda-path.txt'), A) then
          RaiseException('Saved Conda path missing');
        CondaExe := Trim(String(A));
        if not FileExists(CondaExe) then RaiseException('Saved Conda executable missing');
        RunChecked(CondaExe, 'env remove --prefix ' + Q(P) + ' --yes', ExpandConstant('{app}'));
      end;
      { Conda may leave untracked upstream executables and notices. }
      if DirExists(P) then
        if not DelTree(P, True, True, True) then
          RaiseException('Some runtime files could not be removed. Close LocAlignR and R sessions.');
      RuntimeRemoved := not DirExists(P);
      if not RuntimeRemoved then RaiseException('Runtime directory still exists.');
    except
      Log('Environment removal failed: ' + GetExceptionMessage);
      if not UninstallSilent then MsgBox('Runtime cleanup incomplete at ' + P + #13#10 +
        GetExceptionMessage + #13#10 + 'Private Miniforge will be retained.', mbError, MB_OK);
    end;
  end;
  if RuntimeRemoved then begin
    DeleteFile(ExpandConstant('{app}\runtime-owned.txt'));
    DeleteFile(ExpandConstant('{app}\conda-path.txt'));
  end;
  if RuntimeRemoved and RemovePrivateConda and
     OwnershipMatches('miniforge-owned.txt', 'LocAlignR private Miniforge v1') then begin
    try
      U := Root + '\Uninstall-Miniforge3.exe';
      if not FileExists(U) then RaiseException('Official Miniforge uninstaller not found.');
      { Use the upstream interactive uninstaller; do not request shared cache/config cleanup. }
      Log('Starting private Miniforge uninstaller: ' + U);
      if not Exec(U, '', ExpandConstant('{app}'), SW_SHOWNORMAL, ewWaitUntilTerminated, RC) then
        RaiseException('Cannot launch Miniforge uninstaller: ' + SysErrorMessage(RC));
      if (RC <> 0) or DirExists(Root) then
        RaiseException('Miniforge cleanup not confirmed. Check the private installation directory.');
      DeleteFile(ExpandConstant('{app}\miniforge-owned.txt'));
    except
      Log('Private Miniforge removal incomplete: ' + GetExceptionMessage);
      if not UninstallSilent then MsgBox(GetExceptionMessage + #13#10 + Root, mbInformation, MB_OK);
    end;
  end;
  { Preserve all databases, R user configuration and shared Conda installations. }
end;
