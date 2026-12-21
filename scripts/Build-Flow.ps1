# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
    [ValidateSet('All', 'Dependencies', 'Build')]
    [string] $Stage = 'All',
    [ValidateRange(1, 16)]
    [int] $Jobs = 4,
    [ValidateRange(1, 16)]
    [int] $DependencyJobs = 5,
    [string[]] $Targets = @('flow', 'flow_comp')
)
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$flowRoot = Join-Path $projectRoot 'source-build'
$logs = Join-Path $projectRoot 'build-logs'
$lock = Get-Content -Raw (Join-Path $projectRoot 'upstream.lock.json') | ConvertFrom-Json
$env:GIT_TERMINAL_PROMPT = '0'
$env:GIT_CONFIG_COUNT = '2'
$env:GIT_CONFIG_KEY_0 = 'http.sslVerify'
$env:GIT_CONFIG_VALUE_0 = 'true'
$env:GIT_CONFIG_KEY_1 = 'http.https://github.com.sslVerify'
$env:GIT_CONFIG_VALUE_1 = 'true'
New-Item -ItemType Directory -Force $logs | Out-Null

function Invoke-Checked {
    param([string] $Program, [string[]] $Arguments, [string] $Log)
    & $Program @Arguments 2>&1 | Tee-Object -FilePath $Log
    if ($LASTEXITCODE -ne 0) { throw "$Program failed ($LASTEXITCODE). See $Log" }
}

function Ensure-PinnedSource {
    param([string] $Path, [string] $Repository, [string] $Commit, [string] $Mirror, [switch] $ZoltanOnly)
    if (!(Test-Path (Join-Path $Path '.git'))) {
        New-Item -ItemType Directory -Force $Path | Out-Null
        git init --quiet $Path
        if ($LASTEXITCODE -ne 0) { throw "Cannot initialize $Path" }
        git -C $Path config core.autocrlf false
        git -C $Path remote add origin $Repository
    }
    $actual = git -C $Path rev-parse --verify HEAD 2>$null
    if ($LASTEXITCODE -ne 0) {
        $fetch = @('-C', $Path, 'fetch', '--depth', '1')
        if ($ZoltanOnly) { $fetch += '--filter=blob:none' }
        $fetch += @('origin', $Commit)
        git @fetch
        if ($LASTEXITCODE -ne 0 -and $Mirror) {
            git -C $Path remote set-url origin $Mirror
            git @fetch
        }
        if ($LASTEXITCODE -ne 0) { throw "Cannot fetch pinned revision $Commit for $Path" }
        if ($ZoltanOnly) {
            # TriBITS reads package dependency metadata even for disabled packages.
            $metadata = @(git -C $Path ls-tree -r --name-only FETCH_HEAD |
                Where-Object { $_ -like 'packages/*' -and ($_ -match '/cmake/[^/]+\.cmake$' -or $_ -match '/CMakeLists\.txt$') } |
                ForEach-Object { '/' + $_ })
            (@('/*', '!/*/', '/cmake/', '/commonTools/', '/packages/zoltan/') + $metadata) |
                git -C $Path sparse-checkout set --no-cone --stdin
            if ($LASTEXITCODE -ne 0) { throw 'Cannot prepare Zoltan source checkout' }
        }
        git -C $Path checkout --quiet --detach FETCH_HEAD
        if ($LASTEXITCODE -ne 0) { throw "Cannot check out $Commit" }
        $actual = git -C $Path rev-parse HEAD
    }
    if ($LASTEXITCODE -ne 0 -or $actual -ne $Commit) {
        throw "$Path must be at the locked revision $Commit"
    }
}
function Apply-PinnedPatch {
    param([string] $Repository, [string] $Patch)
    git -C $Repository apply --reverse --check $Patch 2>$null
    if ($LASTEXITCODE -eq 0) { return }
    git -C $Repository apply --check $Patch
    if ($LASTEXITCODE -ne 0) { throw "Patch conflicts: $Patch" }
    git -C $Repository apply $Patch
    if ($LASTEXITCODE -ne 0) { throw "Cannot apply $Patch" }
}

Ensure-PinnedSource $flowRoot $lock.windows_flow.repository $lock.windows_flow.commit
foreach ($name in 'dune-common', 'dune-geometry', 'dune-grid', 'dune-istl') {
    $source = $lock.dependency_sources.$name
    Ensure-PinnedSource (Join-Path $flowRoot "src/$name") $source.repository $source.commit "https://github.com/dune-project/$name.git"
}
foreach ($name in 'opm-common', 'opm-grid', 'opm-simulators') {
    $source = $lock.windows_flow.modules.$name
    Ensure-PinnedSource (Join-Path $flowRoot "src/$name") $source.repository $source.commit
}
$source = $lock.dependency_sources.vcpkg
Ensure-PinnedSource (Join-Path $flowRoot 'vcpkg') $source.repository $source.commit
$source = $lock.dependency_sources.trilinos
Ensure-PinnedSource (Join-Path $flowRoot 'deps/Trilinos') $source.repository $source.commit -ZoltanOnly
Apply-PinnedPatch (Join-Path $flowRoot 'src/dune-common') (Join-Path $flowRoot 'patches/dune-common-windows.patch')
Apply-PinnedPatch (Join-Path $flowRoot 'src/dune-grid') (Join-Path $flowRoot 'patches/dune-grid-windows.patch')
Apply-PinnedPatch $flowRoot (Join-Path $projectRoot 'patches/flow/local-intelmpi.patch')
Apply-PinnedPatch $flowRoot (Join-Path $projectRoot 'patches/flow/bootstrap-toolchain.patch')
Apply-PinnedPatch (Join-Path $flowRoot 'vcpkg') (Join-Path $projectRoot 'patches/flow/vcpkg-fortran.patch')

$mpiPackage = Join-Path $projectRoot 'IntelMPI'
$mpi = Join-Path $mpiPackage 'Library'
$mpiVersion = $lock.tested_runtime.mpi.Replace('Intel MPI ', '')
$fabricVersion = $lock.tested_runtime.libfabric
if (!(Test-Path (Join-Path $mpi 'bin/impi.dll'))) {
    $runtimeDownload = Join-Path $projectRoot "downloads/impi-runtime-$mpiVersion"
    Invoke-Checked python @('-m', 'pip', 'install', '--upgrade', '--no-deps', '--target', $runtimeDownload, "impi-rt==$mpiVersion", "modified-libfabric==$fabricVersion") (Join-Path $logs 'flow-intelmpi-runtime.log')
    New-Item -ItemType Directory -Force $mpiPackage | Out-Null
    Copy-Item -Path (Join-Path $runtimeDownload '*') -Destination $mpiPackage -Recurse -Force
}
if (!(Test-Path (Join-Path $mpi 'lib/impi.lib')) -or !(Test-Path (Join-Path $mpi 'include/mpi.h'))) {
    $sdk = Join-Path $projectRoot "downloads/impi-devel-$mpiVersion"
    Invoke-Checked python @('-m', 'pip', 'install', '--upgrade', '--no-deps', '--target', $sdk, "impi-devel==$mpiVersion") (Join-Path $logs 'flow-intelmpi-sdk.log')
    foreach ($subdir in 'include', 'lib') {
        $destination = Join-Path $mpi $subdir
        New-Item -ItemType Directory -Force $destination | Out-Null
        Copy-Item -Path (Join-Path $sdk "Library/$subdir/*") -Destination $destination -Recurse -Force
    }
}
foreach ($file in 'bin/impi.dll', 'bin/mpiexec.exe', 'lib/impi.lib', 'include/mpi.h') {
    if (!(Test-Path (Join-Path $mpi $file))) { throw "Missing Intel MPI file: $file" }
}

# The harness loads the VS x64 environment. Keep the parent project root
# in a distinct variable because setup-env defines its own $Root.
. (Join-Path $flowRoot 'setup-env.ps1')
$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = if ($env:OPM_VISUAL_STUDIO_PATH) { $env:OPM_VISUAL_STUDIO_PATH } else { & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
$ninja = if ($env:OPM_WINDOWS_TOOL_PATH) { (Get-Command ninja -ErrorAction Stop).Source } else { Join-Path $vs 'Common7/IDE/CommonExtensions/Microsoft/CMake/Ninja/ninja.exe' }
if (!(Test-Path $ninja)) { $ninja = (Get-Command ninja -ErrorAction Stop).Source }
$env:PATH = "$(Split-Path $ninja);$(Join-Path $mpi 'bin');$env:PATH"
$env:OPM_INTEL_MPI_ROOT = $mpi
$env:I_MPI_ROOT = $mpi

$triplets = Join-Path $projectRoot 'scripts/flow-triplets'
$downloads = Join-Path $projectRoot 'downloads/vcpkg'
$cache = Join-Path $projectRoot 'build-cache/vcpkg'
$portTrees = Join-Path $projectRoot 'build-flow-cache/t'
$portPackages = Join-Path $projectRoot 'build-flow-cache/p'
New-Item -ItemType Directory -Force $downloads, $cache, $portTrees, $portPackages | Out-Null
$env:VCPKG_OVERLAY_TRIPLETS = $triplets
$env:VCPKG_DOWNLOADS = $downloads
$env:VCPKG_BINARY_SOURCES = "clear;files,$cache,readwrite"
$env:VCPKG_MAX_CONCURRENCY = "$DependencyJobs"
$env:VCPKG_DISABLE_METRICS = '1'
$vcpkg = Join-Path $flowRoot 'vcpkg/vcpkg.exe'
$packages = @('suitesparse-umfpack', 'fmt', 'lapack', 'boost-test', 'boost-date-time',
              'boost-property-tree', 'boost-mpl', 'boost-range', 'boost-spirit',
              'boost-filesystem', 'boost-system', 'boost-iostreams')

Push-Location $flowRoot
try {
    if ($Stage -ne 'Build') {
        if (!(Test-Path $vcpkg)) {
            Invoke-Checked (Join-Path $flowRoot 'vcpkg/bootstrap-vcpkg.bat') @('-disableMetrics') (Join-Path $logs 'flow-vcpkg-bootstrap.log')
        }
        $arguments = @('install', '--triplet', 'x64-windows', '--host-triplet', 'x64-windows',
            "--overlay-triplets=$triplets", "--x-buildtrees-root=$portTrees",
            "--x-packages-root=$portPackages", '--clean-buildtrees-after-build', '--clean-packages-after-build') + $packages
        Invoke-Checked $vcpkg $arguments (Join-Path $logs 'flow-dependencies-release.log')
    }
    if ($Stage -ne 'Dependencies') {
        & (Join-Path $flowRoot 'build-intelmpi.ps1') -Jobs $Jobs -SimTarget $Targets 2>&1 |
            Tee-Object -FilePath (Join-Path $logs 'flow-source-intelmpi.log')
        if ($LASTEXITCODE -ne 0) { throw 'Flow source build failed' }
        $bin = Join-Path $flowRoot 'build-impi/opm-simulators/bin'
        foreach ($target in $Targets) {
            if (!(Test-Path (Join-Path $bin "$target.exe"))) { throw "Missing source-built simulator: $target" }
        }
        Write-Host "Native Flow binaries: $bin"
    }
} finally {
    Pop-Location
}
