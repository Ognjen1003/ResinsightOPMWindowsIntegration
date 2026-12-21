$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vsPath = if ($env:OPM_VISUAL_STUDIO_PATH) { $env:OPM_VISUAL_STUDIO_PATH } else { & $vswhere -products '*' -latest -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
if (!$vsPath) { throw 'MSVC C++ toolset not found' }
$vcvars = Join-Path $vsPath 'VC\Auxiliary\Build\vcvars64.bat'
$buildDir = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Path $buildDir -Force | Out-Null
$env:TEMP = $buildDir
$env:TMP = $buildDir
$cmd = Join-Path $buildDir 'build-launcher.cmd'
$resource = Join-Path $buildDir 'OPMResInsight.res'
$commands = @(
    '@echo off',
    ('call "' + $vcvars + '" > nul'),
    'if errorlevel 1 exit /b 1',
    ('cd /d "' + $PSScriptRoot + '"'),
    ('rc /nologo /fo "' + $resource + '" OPMResInsight.rc'),
    'if errorlevel 1 exit /b 1',
    ('cl /nologo /std:c++17 /EHsc /O2 /MT /DUNICODE /D_UNICODE "' + (Join-Path $PSScriptRoot 'OPMResInsight.cpp') + '" "' + $resource + '" /Fo:"' + (Join-Path $buildDir 'OPMResInsight.obj') + '" /Fe:"' + (Join-Path $root 'OPMResInsight.exe') + '" /link /SUBSYSTEM:WINDOWS Advapi32.lib Shell32.lib User32.lib'),
    'exit /b %errorlevel%'
)
Set-Content -LiteralPath $cmd -Value $commands -Encoding Ascii
& cmd.exe /d /c $cmd
if ($LASTEXITCODE -ne 0) { throw "Launcher build failed: $LASTEXITCODE" }
Get-Item -LiteralPath (Join-Path $root 'OPMResInsight.exe') | Select-Object Name,Length,@{Name='Version';Expression={$_.VersionInfo.ProductVersion}}
