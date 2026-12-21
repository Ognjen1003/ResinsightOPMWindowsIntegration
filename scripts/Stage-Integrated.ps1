# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
    [string] $FlowBin,
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_-]*$')]
    [string] $Name = 'install'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$guiBuild = Join-Path $root 'build-resinsight'
$guiInstall = Join-Path $guiBuild 'install'
if (!$FlowBin) { $FlowBin = Join-Path $root 'source-build/build-impi/opm-simulators/bin' }
$FlowBin = (Resolve-Path $FlowBin).Path
$mpiSource = Join-Path $root 'IntelMPI/Library'
foreach ($file in (Join-Path $guiInstall 'bin/ResInsight.exe'), (Join-Path $guiBuild 'ResInsight.exe'),
                  (Join-Path $FlowBin 'flow.exe'), (Join-Path $FlowBin 'flow_comp.exe'),
                  (Join-Path $mpiSource 'bin/impi.dll'), (Join-Path $mpiSource 'bin/mpiexec.exe')) {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Required build output is missing: $file" }
}

$parent = Join-Path $root 'build-integrated'
New-Item -ItemType Directory -Force $parent | Out-Null
$parent = (Resolve-Path $parent).Path
$stamp = Get-Date -Format yyyyMMdd-HHmmssfff
$candidate = Join-Path $parent "stage-$stamp"
$destination = Join-Path $parent $Name
New-Item -ItemType Directory $candidate | Out-Null
Copy-Item -Path (Join-Path $guiInstall '*') -Destination $candidate -Recurse
# An incremental GUI build may have linked a newer executable since installation.
Copy-Item -LiteralPath (Join-Path $guiBuild 'ResInsight.exe') -Destination (Join-Path $candidate 'bin/ResInsight.exe') -Force

$solverRoot = Join-Path $candidate 'bin/opm-flow'
$solverBin = Join-Path $solverRoot 'bin'
$mpiPackage = Join-Path $solverRoot 'IntelMPI'
$mpiRuntime = Join-Path $mpiPackage 'Library'
$licenses = Join-Path $solverRoot 'licenses'
New-Item -ItemType Directory -Force $solverBin, $mpiRuntime, $licenses | Out-Null
foreach ($exe in 'flow.exe', 'flow_comp.exe') {
    Copy-Item -LiteralPath (Join-Path $FlowBin $exe) -Destination $solverBin
}
Get-ChildItem -LiteralPath $FlowBin -File -Filter '*.dll' |
    Where-Object Name -NotLike 'boost_unit_test*' |
    Copy-Item -Destination $solverBin

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = if ($env:OPM_VISUAL_STUDIO_PATH) { $env:OPM_VISUAL_STUDIO_PATH } else { & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
if (!$vs) { throw 'MSVC runtime redistributable directory was not found' }
$redist = Get-ChildItem (Join-Path $vs 'VC/Redist/MSVC') -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'x64') } | Sort-Object Name -Descending | Select-Object -First 1
$crt = Get-ChildItem (Join-Path $redist.FullName 'x64') -Directory -Filter 'Microsoft.VC14*.CRT' | Select-Object -First 1
if (!$crt) { throw 'MSVC x64 CRT redistributable directory was not found' }
Get-ChildItem -LiteralPath $crt.FullName -File -Filter '*.dll' | Copy-Item -Destination $solverBin -Force
$omp = Get-ChildItem -LiteralPath $redist.FullName -Recurse -File -Filter 'libomp140.x86_64.dll' | Select-Object -First 1
if ($omp) { Copy-Item -LiteralPath $omp.FullName -Destination $solverBin -Force }
if (!(Test-Path (Join-Path $solverBin 'libomp140.x86_64.dll'))) { throw 'LLVM OpenMP runtime is missing' }

# Preserve Intel MPI's runtime layout while omitting its development headers.
Get-ChildItem -LiteralPath $mpiSource -Force |
    Where-Object Name -Ne 'include' |
    Copy-Item -Destination $mpiRuntime -Recurse
Get-ChildItem (Join-Path $root 'IntelMPI') -Directory -Filter '*.dist-info' |
    Where-Object Name -NotLike 'impi_devel*' |
    Copy-Item -Destination $mpiPackage -Recurse

foreach ($name in 'opm-common', 'opm-grid', 'opm-simulators') {
    $module = Join-Path $root "source-build/src/$name"
    $notice = Get-ChildItem -LiteralPath $module -File | Where-Object Name -In 'COPYING','LICENSE','LICENSE.txt' | Select-Object -First 1
    if ($notice) { Copy-Item -LiteralPath $notice.FullName -Destination (Join-Path $licenses "$name-LICENSE.txt") }
}
$harnessLicense = Join-Path $root 'source-build/LICENSE'
if (Test-Path $harnessLicense) { Copy-Item -LiteralPath $harnessLicense -Destination (Join-Path $licenses 'Windows-build-harness-LICENSE.txt') }
Copy-Item -LiteralPath (Join-Path $root 'upstream.lock.json') -Destination $candidate
@('@echo off', 'start "" "%~dp0bin\ResInsight.exe" %*') | Set-Content -Encoding Ascii (Join-Path $candidate 'Start-ResInsight.cmd')

# Replace only the explicitly named generated install directory. Keep its
# previous version locally until the new package has passed validation.
$resolvedCandidate = (Resolve-Path $candidate).Path
if (!$resolvedCandidate.StartsWith($parent + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Unexpected integration staging path'
}
if (Test-Path -LiteralPath $destination) {
    $resolvedDestination = (Resolve-Path $destination).Path
    if (!$resolvedDestination.StartsWith($parent + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Unexpected existing integration directory'
    }
    Move-Item -LiteralPath $resolvedDestination -Destination (Join-Path $parent "previous-$Name-$stamp")
}
Move-Item -LiteralPath $resolvedCandidate -Destination $destination
Write-Host "Integrated GUI: $(Join-Path $destination 'bin/ResInsight.exe')"
