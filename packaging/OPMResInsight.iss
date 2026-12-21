[Setup]
AppId=OPMResInsight.Local
AppName=OPM ResInsight
AppVersion=0.1.0
AppPublisher=Local OPM Flow and ResInsight integration
DefaultDirName={localappdata}\Programs\OPMResInsight
DefaultGroupName=OPM ResInsight
OutputDir=..\dist
OutputBaseFilename=OPMResInsight-0.1.0-Setup-local
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\launcher\AppLogo48x48.ico
UninstallDisplayIcon={app}\OPMResInsight.exe
RestartApplications=no
VersionInfoVersion=0.1.0.0
VersionInfoDescription=OPM ResInsight local Windows installer

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts"; Flags: unchecked

[Files]
Source: "..\dist\OPMResInsight-0.1.0-win64\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\OPM ResInsight"; Filename: "{app}\OPMResInsight.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\OPM ResInsight"; Filename: "{app}\OPMResInsight.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\OPMResInsight.exe"; Description: "Launch OPM ResInsight"; Flags: nowait postinstall skipifsilent

[Code]
const
  FlowSettings = 'Software\Ceetron\ResInsight\RiaPreferencesOpm';

procedure ClearInstalledPath(const ValueName, InstalledPath: String);
var
  CurrentValue: String;
begin
  if RegQueryStringValue(HKCU, FlowSettings, ValueName, CurrentValue) then
    if CompareText(CurrentValue, InstalledPath) = 0 then
      RegDeleteValue(HKCU, FlowSettings, ValueName);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    ClearInstalledPath('opmFlowCommand',
      ExpandConstant('{app}\Flow\opm-flow-master-2026-12-04-impi\bin\flow.exe'));
    ClearInstalledPath('mpirunCommand',
      ExpandConstant('{app}\IntelMPI\Library\bin\mpiexec.exe'));
  end;
end;
