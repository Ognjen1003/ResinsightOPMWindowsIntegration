# SPDX-License-Identifier: GPL-3.0-or-later
# Compatible with the inbox Windows PowerShell 5.1 and PowerShell 7.
[CmdletBinding()]
param(
    [string] $ProjectRoot,
    [string] $QtRoot,
    [ValidateRange(1, 16)]
    [int] $GuiJobs = 3,
    [ValidateRange(1, 16)]
    [int] $FlowJobs = 2,
    [ValidateRange(1, 16)]
    [int] $DependencyJobs = 3,
    [switch] $PrepareOnly
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if (!$env:LOCALAPPDATA -or ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -and $env:PROCESSOR_ARCHITEW6432 -ne 'AMD64')) {
    throw 'This bootstrap requires an x64 Windows installation.'
}
if (!$ProjectRoot) {
    if (Test-Path (Join-Path $PSScriptRoot 'scripts/Build-Integrated.ps1')) {
        $ProjectRoot = $PSScriptRoot
    } else {
        $ProjectRoot = Join-Path $env:LOCALAPPDATA 'ri-opm'
        if ($ProjectRoot -match '\s') { $ProjectRoot = Join-Path $env:SystemDrive 'src/ri-opm' }
    }
}
$ProjectRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ProjectRoot)
if ($ProjectRoot -match '\s') {
    throw 'Choose a short writable -ProjectRoot without spaces. The current Flow compiler flags require this.'
}
$repository = 'https://github.com/Ognjen1003/ResinsightOPMWindowsIntegration.git'
$buildScript = Join-Path $ProjectRoot 'scripts/Build-Integrated.ps1'
if ((Test-Path $ProjectRoot) -and !(Test-Path (Join-Path $ProjectRoot '.git'))) {
    $unexpected = @(Get-ChildItem -LiteralPath $ProjectRoot -Force | Where-Object { $_.Name -notin @('downloads', 'build-logs') })
    if ($unexpected.Count) { throw "The destination is not an empty or existing project checkout: $ProjectRoot" }
}
$cache = Join-Path $ProjectRoot 'downloads/bootstrap'
New-Item -ItemType Directory -Force -Path $ProjectRoot, $cache | Out-Null

function Invoke-Checked {
    param([string] $Program, [string[]] $Arguments)
    & $Program @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Program failed with exit code $LASTEXITCODE" }
}

function Prepend-Path {
    param([string] $Directory)
    $env:PATH = "$Directory;$env:PATH"
}

function Find-CommandPath {
    param([string] $Name)
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
}

function Receive-Download {
    param([string] $Uri, [string] $Name, [string] $Sha256)
    $destination = Join-Path $cache $Name
    if ($Sha256 -and (Test-Path -LiteralPath $destination) -and
        (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -eq $Sha256) {
        Write-Host "Using cached $Name"
        return $destination
    }
    $partial = "$destination.partial"
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            Write-Host "Downloading $Name (attempt $attempt/3)"
            $curl = Find-CommandPath 'curl.exe'
            if ($curl) {
                & $curl --fail --location --silent --show-error --connect-timeout 30 --max-time 600 --output $partial $Uri
                if ($LASTEXITCODE -ne 0) { throw "Download failed with curl exit code $LASTEXITCODE" }
            } else {
                Invoke-WebRequest -Uri $Uri -UseBasicParsing -OutFile $partial -TimeoutSec 600
            }
            if ($Sha256 -and (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash -ne $Sha256) {
                throw "SHA-256 verification failed for $Name"
            }
            Move-Item -LiteralPath $partial -Destination $destination -Force
            return $destination
        } catch {
            if ($attempt -eq 3) { throw }
            Write-Warning $_.Exception.Message
        }
    }
}

function Test-ToolVersion {
    param([string] $Executable, [string] $VersionPattern)
    if (!$Executable -or !(Test-Path -LiteralPath $Executable -PathType Leaf)) { return $false }
    try {
        $version = (& $Executable --version 2>$null) -join ' '
        return ($LASTEXITCODE -eq 0 -and $version -match $VersionPattern)
    } catch { return $false }
}

function Use-PortableTool {
    param(
        [string] $Name,
        [string[]] $ExistingPaths,
        [string] $VersionPattern,
        [string] $Folder,
        [string] $RelativeExecutable,
        [string] $Uri,
        [string] $Sha256
    )
    $directory = Join-Path $cache $Folder
    $localExecutable = Join-Path $directory $RelativeExecutable
    foreach ($candidate in @($ExistingPaths) + @($localExecutable)) {
        if (Test-ToolVersion $candidate $VersionPattern) {
            Write-Host "Using $Name at $candidate"
            Prepend-Path (Split-Path -Parent $candidate)
            return $candidate
        }
    }
    $archive = Receive-Download $Uri ([IO.Path]::GetFileName($Uri)) $Sha256
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    Expand-Archive -LiteralPath $archive -DestinationPath $directory -Force
    if (!(Test-ToolVersion $localExecutable $VersionPattern)) {
        throw "$Name could not be initialized from $archive"
    }
    Write-Host "Prepared $Name at $localExecutable"
    Prepend-Path (Split-Path -Parent $localExecutable)
    return $localExecutable
}

# These portable downloads are the official release artifacts, with SHA-256
# values checked against the release records.
$gitPackage = @{
    Name = 'Git'
    ExistingPaths = @((Find-CommandPath 'git.exe'))
    VersionPattern = 'git version 2\.(4[6-9]|[5-9][0-9])\.'
    Folder = 'mingit-2.46.2'
    RelativeExecutable = 'cmd/git.exe'
    Uri = 'https://github.com/git-for-windows/git/releases/download/v2.46.2.windows.1/MinGit-2.46.2-64-bit.zip'
    Sha256 = '0dca60869825ceb8b6108be69f0c536174fbca45e11300f2c14c34632d8238ed'
}
$git = Use-PortableTool @gitPackage

$env:GIT_TERMINAL_PROMPT = '0'
$gitOptions = @('-c', 'http.sslVerify=true', '-c', 'http.https://github.com.sslVerify=true', '-C', $ProjectRoot)
if (!(Test-Path (Join-Path $ProjectRoot '.git'))) {
    # Git init permits the ignored bootstrap cache to exist before source
    # checkout, so no additional tool installation directory is necessary.
    Invoke-Checked $git ($gitOptions + @('init', '--initial-branch=main'))
    Invoke-Checked $git ($gitOptions + @('config', 'core.longpaths', 'true'))
    Invoke-Checked $git ($gitOptions + @('config', 'core.autocrlf', 'false'))
    Invoke-Checked $git ($gitOptions + @('remote', 'add', 'origin', $repository))
}
if (!(Test-Path $buildScript)) {
    $remotes = @(& $git @gitOptions remote)
    if ($LASTEXITCODE -ne 0) { throw "Could not inspect repository: $ProjectRoot" }
    if ('origin' -notin $remotes) { Invoke-Checked $git ($gitOptions + @('remote', 'add', 'origin', $repository)) }
    $origin = & $git @gitOptions remote get-url origin
    if ($LASTEXITCODE -ne 0 -or $origin -ne $repository) {
        throw "The existing repository is not the expected integration checkout: $ProjectRoot"
    }
    & $git @gitOptions rev-parse --verify --quiet HEAD 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { throw "An existing commit is missing the build script: $ProjectRoot" }
    Invoke-Checked $git ($gitOptions + @('fetch', 'origin', 'main'))
    Invoke-Checked $git ($gitOptions + @('checkout', '-B', 'main', '--track', 'origin/main'))
}
if (!(Test-Path $buildScript) -or !(Test-Path (Join-Path $ProjectRoot 'upstream.lock.json'))) {
    throw "Source checkout is incomplete: $ProjectRoot"
}
Write-Host "Source checkout: $ProjectRoot"

$cmakePackage = @{
    Name = 'CMake'
    ExistingPaths = @((Find-CommandPath 'cmake.exe'))
    VersionPattern = '^cmake version 4\.0\.2\b'
    Folder = 'cmake-4.0.2'
    RelativeExecutable = 'cmake-4.0.2-windows-x86_64/bin/cmake.exe'
    Uri = 'https://github.com/Kitware/CMake/releases/download/v4.0.2/cmake-4.0.2-windows-x86_64.zip'
    Sha256 = '109ec7de10416d6d78991bab9714d2cb1ccb71d1b436dff42ec978dd283c29fc'
}
$cmake = Use-PortableTool @cmakePackage

function Test-Python {
    param([string] $Executable)
    if (!$Executable -or $Executable -match '\\WindowsApps\\' -or !(Test-Path -LiteralPath $Executable)) { return $false }
    try {
        & $Executable -c 'import struct, sys, pip; sys.exit(0 if sys.version_info[:2] == (3, 13) and struct.calcsize(''P'') == 8 else 1)' 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
}

$pythonDirectory = Join-Path $env:LOCALAPPDATA 'Programs/Python/Python313'
$python = $null
foreach ($candidate in @((Find-CommandPath 'python.exe'), (Join-Path $pythonDirectory 'python.exe'))) {
    if (Test-Python $candidate) { $python = $candidate; break }
}
if (!$python) {
    $installer = Receive-Download 'https://www.python.org/ftp/python/3.13.2/python-3.13.2-amd64.exe' 'python-3.13.2-amd64.exe' '9aaa1075d0bd3e8abd0623d2d05de692ff00780579e1b232f259028bac19bb51'
    $arguments = @('/quiet', 'InstallAllUsers=0', ('TargetDir="' + $pythonDirectory + '"'), 'Include_pip=1', 'Include_launcher=0', 'Include_test=0', 'Include_doc=0', 'Include_tcltk=0', 'Shortcuts=0', 'AssociateFiles=0', 'PrependPath=0')
    Write-Host 'Installing Python 3.13.2 x64 for the current user'
    $process = Start-Process -FilePath $installer -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Python installer failed with exit code $($process.ExitCode)" }
    $python = Join-Path $pythonDirectory 'python.exe'
    if (!(Test-Python $python)) { throw 'Installed Python does not provide the required x64 interpreter and pip.' }
}
# Keep build-time pip packages isolated from the user's Python installation.
$pythonEnvironment = Join-Path $cache 'python-env'
$environmentPython = Join-Path $pythonEnvironment 'Scripts/python.exe'
if (!(Test-Python $environmentPython)) {
    Invoke-Checked $python @('-m', 'venv', $pythonEnvironment)
    if (!(Test-Python $environmentPython)) { throw 'Could not initialize the project Python environment.' }
}
$python = $environmentPython
Prepend-Path (Split-Path -Parent $python)
Write-Host "Using project Python at $python"

$vswhere = Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vsVersionRange = '[17.0,18.0)'
$vcComponent = 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64'
$sdkComponent = 'Microsoft.VisualStudio.Component.Windows11SDK.26100'
function Find-VisualStudio {
    if (!(Test-Path $vswhere)) { return }
    $installation = & $vswhere -latest -products '*' -version $vsVersionRange -requires $vcComponent $sdkComponent -property installationPath
    if ($LASTEXITCODE -ne 0 -or !$installation -or
        !(Test-Path (Join-Path $installation 'VC/Auxiliary/Build/vcvars64.bat')) -or
        !(Test-Path (Join-Path $installation 'VC/Redist/MSVC')) -or
        !(Test-Path (Join-Path $installation 'VC/Tools/MSVC'))) { return }
    $toolset = Get-ChildItem (Join-Path $installation 'VC/Tools/MSVC') -Directory | Sort-Object Name -Descending | Select-Object -First 1
    $runtime = Get-ChildItem (Join-Path $installation 'VC/Redist/MSVC') -Recurse -File -Filter 'libomp140.x86_64.dll' | Select-Object -First 1
    if ($toolset -and $runtime -and (Test-Path (Join-Path $toolset.FullName 'lib/x64/libomp.lib'))) {
        return $installation
    }
}
$vs = Find-VisualStudio
if (!$vs) {
    $installer = Receive-Download 'https://aka.ms/vs/17/release/vs_buildtools.exe' 'vs_buildtools_2022.exe'
    $signature = Get-AuthenticodeSignature -LiteralPath $installer
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Microsoft Corporation') {
        throw 'Microsoft Visual Studio Build Tools bootstrapper signature verification failed.'
    }
    $arguments = @('--passive', '--wait', '--norestart', '--add', 'Microsoft.VisualStudio.Workload.VCTools',
        '--add', $vcComponent, '--add', $sdkComponent, '--add', 'Microsoft.VisualStudio.Component.VC.CMake.Project',
        '--add', 'Microsoft.VisualStudio.Component.VC.Redist.14.Latest')
    if (Test-Path $vswhere) {
        $existing = & $vswhere -latest -products Microsoft.VisualStudio.Product.BuildTools -version $vsVersionRange -property installationPath
        if ($existing) {
            $arguments = @('modify', '--installPath', ('"' + $existing + '"')) + $arguments
        }
    }
    Write-Host 'Installing Visual Studio 2022 C++ Build Tools. Windows may display a UAC elevation prompt.'
    $process = Start-Process -FilePath $installer -ArgumentList $arguments -Verb RunAs -Wait -PassThru
    if ($process.ExitCode -in 3010, 1641) {
        throw 'Visual Studio installation requires a restart. Restart Windows and rerun this bootstrap; completed downloads and tools will be reused.'
    }
    if ($process.ExitCode -ne 0) { throw "Visual Studio installer failed with exit code $($process.ExitCode)" }
    $vs = Find-VisualStudio
    if (!$vs) { throw 'Visual Studio 2022 C++ tools, Windows SDK 26100 or the LLVM OpenMP runtime were not found after installation.' }
}
Write-Host "Using Visual Studio 2022 at $vs"

$vsNinja = Join-Path $vs 'Common7/IDE/CommonExtensions/Microsoft/CMake/Ninja/ninja.exe'
$ninjaPackage = @{
    Name = 'Ninja'
    ExistingPaths = @((Find-CommandPath 'ninja.exe'), $vsNinja)
    VersionPattern = '^1\.12\.1\b'
    Folder = 'ninja-1.12.1'
    RelativeExecutable = 'ninja.exe'
    Uri = 'https://github.com/ninja-build/ninja/releases/download/v1.12.1/ninja-win.zip'
    Sha256 = 'f550fec705b6d6ff58f2db3c374c2277a37691678d6aba463adcbb129108467a'
}
$ninja = Use-PortableTool @ninjaPackage
$pwshPackage = @{
    Name = 'PowerShell 7'
    ExistingPaths = @((Find-CommandPath 'pwsh.exe'))
    VersionPattern = '^PowerShell 7\.'
    Folder = 'powershell-7.6.6'
    RelativeExecutable = 'pwsh.exe'
    Uri = 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.6/PowerShell-7.6.6-win-x64.zip'
    Sha256 = '02fe458be20493fbdf43f61ea20610b811ee6c738ab1676c61b9cfcd1a33c860'
}
$pwsh = Use-PortableTool @pwshPackage

function Test-QtSdk {
    param([string] $Path)
    if (!$Path) { return $false }
    foreach ($config in 'Qt6/Qt6Config.cmake', 'Qt6Svg/Qt6SvgConfig.cmake', 'Qt6NetworkAuth/Qt6NetworkAuthConfig.cmake', 'Qt6Qml/Qt6QmlConfig.cmake') {
        if (!(Test-Path (Join-Path $Path "lib/cmake/$config"))) { return $false }
    }
    foreach ($file in 'bin/Qt6Core.dll', 'bin/Qt6Gui.dll', 'bin/Qt6Widgets.dll', 'bin/Qt6Svg.dll', 'bin/Qt6NetworkAuth.dll', 'bin/Qt6Qml.dll', 'bin/windeployqt.exe', 'plugins/platforms/qwindows.dll') {
        if (!(Test-Path (Join-Path $Path $file))) { return $false }
    }
    $qmake = Join-Path $Path 'bin/qmake.exe'
    if (!(Test-Path $qmake)) { return $false }
    try {
        $version = & $qmake -query QT_VERSION 2>$null
        return ($LASTEXITCODE -eq 0 -and $version -eq '6.10.1')
    } catch { return $false }
}
$qtInstall = Join-Path $ProjectRoot 'downloads/Qt'
$localQt = Join-Path $qtInstall '6.10.1/msvc2022_64'
if ($QtRoot) {
    $QtRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($QtRoot)
    if (!(Test-QtSdk $QtRoot)) { throw "The supplied Qt SDK is missing required modules: $QtRoot" }
} else {
    $QtRoot = $localQt
    $systemQt = Join-Path $env:SystemDrive 'Qt/6.10.1/msvc2022_64'
    if (!(Test-QtSdk $QtRoot) -and (Test-QtSdk $systemQt)) { $QtRoot = $systemQt }
    if (!(Test-QtSdk $QtRoot)) {
        $aqt = Join-Path $ProjectRoot 'downloads/aqt'
        $originalPythonPath = $env:PYTHONPATH
        try {
            $env:PYTHONPATH = (@($aqt, $originalPythonPath) | Where-Object { $_ }) -join ';'
            $aqtReady = $false
            if (Test-Path (Join-Path $aqt 'aqtinstall-3.3.0.dist-info')) {
                try {
                    & $python -m aqt version 2>$null | Out-Null
                    $aqtReady = ($LASTEXITCODE -eq 0)
                } catch { $aqtReady = $false }
            }
            if (!$aqtReady) {
                Invoke-Checked $python @('-m', 'pip', 'install', '--upgrade', '--target', $aqt, 'aqtinstall==3.3.0')
            }
            Write-Host 'Installing Qt 6.10.1 MSVC x64 (Base, SVG, NetworkAuth, QML and Windows graphics runtimes)'
            Invoke-Checked $python @('-m', 'aqt', 'install-qt', 'windows', 'desktop', '6.10.1', 'win64_msvc2022_64',
                '--archives', 'qtbase', 'qtsvg', 'qtdeclarative', 'd3dcompiler_47', 'opengl32sw', '--modules', 'qtnetworkauth',
                '--outputdir', $qtInstall, '--timeout', '30')
        } finally {
            $env:PYTHONPATH = $originalPythonPath
        }
        if (!(Test-QtSdk $QtRoot)) { throw 'Qt installation is incomplete.' }
    }
}
Write-Host "Using Qt SDK at $QtRoot"

# vcvars/VS DevShell can put its own CMake or Ninja earlier on PATH. The
# build scripts restore these selected tool directories after loading MSVC.
$env:OPM_WINDOWS_TOOL_PATH = (@($git, $cmake, $python, $ninja, $pwsh) | ForEach-Object { Split-Path -Parent $_ } | Select-Object -Unique) -join ';'
$env:OPM_VISUAL_STUDIO_PATH = $vs
Prepend-Path $env:OPM_WINDOWS_TOOL_PATH

if ($PrepareOnly) {
    Write-Host 'Preparation completed. Rerun the same bootstrap without -PrepareOnly to build the application.'
    return
}

Write-Host 'Building the integrated native Windows application. The first compilation can take several hours.'
Invoke-Checked $pwsh @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $buildScript,
    '-QtRoot', $QtRoot, '-GuiJobs', "$GuiJobs", '-FlowJobs', "$FlowJobs", '-DependencyJobs', "$DependencyJobs")
$launch = Join-Path $ProjectRoot 'build-integrated/install/Start-ResInsight.cmd'
if (!(Test-Path $launch)) { throw "Build finished without the expected application: $launch" }
Write-Host "Build complete. Start the application with: $launch"
