# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Deck,
    [string] $CompositionalDeck,
    [string] $CandidateBin,
    [string] $ReferenceBin
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (!$CandidateBin) { $CandidateBin = Join-Path $root 'build-integrated/install/bin/opm-flow/bin' }
if (!$ReferenceBin) { $ReferenceBin = Join-Path $root 'Flow/opm-flow-master-2026-12-04-impi/bin' }
$CandidateBin = (Resolve-Path $CandidateBin).Path
$ReferenceBin = (Resolve-Path $ReferenceBin).Path
$Deck = (Resolve-Path $Deck).Path
$mpiRoot = Join-Path $root 'IntelMPI/Library'
$mpiBin = Join-Path $mpiRoot 'bin'
$mpiExec = Join-Path $mpiBin 'mpiexec.exe'
$env:I_MPI_ROOT = $mpiRoot
$env:I_MPI_FABRICS = 'shm'
$env:PATH = "$mpiBin;$env:PATH"
$runRoot = Join-Path $root ('runs/flow-regression-' + (Get-Date -Format yyyyMMdd-HHmmssfff))
New-Item -ItemType Directory -Force $runRoot | Out-Null

function Run-Flow {
    param([string] $Executable, [string] $InputDeck, [string] $OutputDir, [int] $Ranks, [int] $Threads)
    New-Item -ItemType Directory -Force $OutputDir | Out-Null
    $caseName = [IO.Path]::GetFileNameWithoutExtension($InputDeck).ToUpperInvariant()
    $arguments = @($InputDeck, "--output-dir=$OutputDir", "--threads-per-process=$Threads")
    if ($Ranks -gt 1) {
        $program = $mpiExec
        $arguments = @('-n', "$Ranks", $Executable) + $arguments
    } else {
        $program = $Executable
    }
    & $program @arguments 2>&1 | Tee-Object -FilePath (Join-Path $OutputDir 'console.log')
    if ($LASTEXITCODE -ne 0) { throw "Simulation failed: $OutputDir" }
    $report = Join-Path $OutputDir "$caseName.PRT"
    if (!(Test-Path $report)) { throw "Missing Flow report: $report" }
    $text = Get-Content -Raw $report
    if ($text -notmatch '(?m)^Errors\s+0\s*$' -or
        $text -notmatch 'End of simulation' -or
        $text -notmatch "Number of MPI processes:\s+$Ranks") {
        throw "Simulation did not finish cleanly with $Ranks MPI process(es): $report"
    }
}

$caseName = [IO.Path]::GetFileNameWithoutExtension($Deck).ToUpperInvariant()
$referenceExe = Join-Path $ReferenceBin 'flow.exe'
$candidateExe = Join-Path $CandidateBin 'flow.exe'
foreach ($file in $referenceExe, $candidateExe, $mpiExec) {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing executable: $file" }
}

& $referenceExe --version | Set-Content (Join-Path $runRoot 'reference-version.txt')
if ($LASTEXITCODE -ne 0) { throw 'Reference executable version check failed' }
& $candidateExe --version | Set-Content (Join-Path $runRoot 'candidate-version.txt')
if ($LASTEXITCODE -ne 0) { throw 'Candidate executable version check failed' }

$passed = $true
foreach ($ranks in 1, 2) {
    $threads = if ($ranks -eq 1) { 2 } else { 1 }
    $ref = Join-Path $runRoot "reference-$ranks"
    $cand = Join-Path $runRoot "candidate-$ranks"
    Run-Flow $referenceExe $Deck $ref $ranks $threads
    Run-Flow $candidateExe $Deck $cand $ranks $threads
    $comparison = Join-Path $runRoot "comparison-$ranks.json"
    python (Join-Path $root 'validation/compare_eclipse.py') $ref $cand --case $caseName --output $comparison | Out-Null
    $ok = $LASTEXITCODE -eq 0
    $passed = $passed -and $ok
    Write-Host "Comparison ($ranks MPI rank(s)): $(if ($ok) {'PASS'} else {'FAIL'}). $comparison"
}

if ($CompositionalDeck) {
    $comp = Join-Path $CandidateBin 'flow_comp.exe'
    if (!(Test-Path -LiteralPath $comp -PathType Leaf)) { throw 'Source-built compositional solver is missing' }
    Run-Flow $comp (Resolve-Path $CompositionalDeck).Path (Join-Path $runRoot 'compositional') 1 2
    Write-Host 'Compositional simulation: PASS'
}
Write-Host "Validation results: $runRoot"
if (!$passed) { throw 'One or more numerical comparisons failed; inspect the saved JSON results.' }
