param([switch]$Resume)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist 'OPMResInsight-0.1.0-win64'
$archive = Join-Path $dist 'OPMResInsight-0.1.0-win64-local.zip'
if (Test-Path -LiteralPath $archive) {
    throw 'ZIP already exists. Choose a new version before rebuilding.'
}

$packageGui = Join-Path $stage 'ResInsight'
$packageEngine = Join-Path $stage 'Flow\opm-flow-master-2026-12-04-impi'
$packageBin = Join-Path $packageEngine 'bin'
$packageExamples = Join-Path $stage 'examples'
$packageLicenses = Join-Path $stage 'licenses'
$packageSource = Join-Path $stage 'launcher'
if (Test-Path -LiteralPath $stage) {
    if (!$Resume) { throw 'Existing staging directory. Use -Resume after checking its contents.' }
} else {
    New-Item -ItemType Directory -Path $packageGui,$packageBin,$packageExamples,$packageLicenses,$packageSource -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'ResInsight\ResInsight-2026.11.1_win64') -Destination $packageGui -Recurse
    Copy-Item -LiteralPath (Join-Path $root 'IntelMPI') -Destination $stage -Recurse
    $flowSource = Join-Path $root 'Flow\opm-flow-master-2026-12-04-impi'
    Get-ChildItem -LiteralPath (Join-Path $flowSource 'bin') -File | Where-Object {
        $_.Name -in @('flow.exe','flow_comp.exe') -or
        ($_.Extension -eq '.dll' -and $_.Name -notlike 'Qt6*' -and $_.Name -ne 'opengl32sw.dll')
    } | Copy-Item -Destination $packageBin
    Copy-Item -LiteralPath (Join-Path $flowSource 'LICENSE.txt') -Destination (Join-Path $packageLicenses 'OPM-Flow-LICENSE.txt')
    Copy-Item -LiteralPath (Join-Path $flowSource 'README.txt') -Destination (Join-Path $packageLicenses 'OPM-Flow-Build-README.txt')
    Copy-Item -LiteralPath (Join-Path $root 'resinsight-source\COPYING') -Destination (Join-Path $packageLicenses 'ResInsight-COPYING.txt')
    Copy-Item -LiteralPath (Join-Path $root 'source-build\opm-sources.json') -Destination (Join-Path $packageLicenses 'opm-source-revisions.json')
}

Copy-Item -LiteralPath (Join-Path $root 'OPMResInsight.exe') -Destination $stage -Force
foreach ($file in 'OPMResInsight.cpp','OPMResInsight.rc','AppLogo48x48.ico','build.ps1') {
    Copy-Item -LiteralPath (Join-Path $root "launcher\$file") -Destination $packageSource -Force
}
foreach ($deck in 'SPE1CASE1.DATA','1D_COMP.DATA') {
    Copy-Item -LiteralPath (Join-Path $root "input\$deck") -Destination $packageExamples -Force
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'README-HR.md') -Destination $stage -Force

$env:I_MPI_ROOT = Join-Path $stage 'IntelMPI\Library'
$env:PATH = "$env:I_MPI_ROOT\bin;$env:PATH"
& (Join-Path $packageBin 'flow.exe') --version
if ($LASTEXITCODE -ne 0) { throw 'Packaged Flow self-check failed' }

$smokeRoot = Join-Path $root ('runs\package-smoke-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$cases = @(
    @{ Exe = 'flow.exe'; Deck = 'SPE1CASE1.DATA'; Folder = 'spe1' },
    @{ Exe = 'flow_comp.exe'; Deck = '1D_COMP.DATA'; Folder = 'compositional' }
)
foreach ($case in $cases) {
    $out = Join-Path $smokeRoot $case.Folder
    New-Item -ItemType Directory -Path $out -Force | Out-Null
    & (Join-Path $packageBin $case.Exe) (Join-Path $packageExamples $case.Deck) "--output-dir=$out" '--threads-per-process=1' 2>&1 |
        Out-File -LiteralPath (Join-Path $out 'console.log') -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw "Packaged $($case.Deck) simulation failed" }
    Write-Output "Packaged $($case.Deck): PASS"
}

& tar.exe -a -cf $archive -C $stage .
if ($LASTEXITCODE -ne 0) { throw 'Portable ZIP creation failed' }
Get-Item -LiteralPath $archive | Select-Object Name,Length
Get-FileHash -LiteralPath $archive -Algorithm SHA256
