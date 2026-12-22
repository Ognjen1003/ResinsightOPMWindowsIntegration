# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $QtRoot,
    [ValidateSet('All', 'Configure', 'Build')]
    [string] $Stage = 'All',
    [ValidateRange(1, 32)]
    [int] $Jobs = 5,
    [switch] $InitializeSources
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$source = Join-Path $root 'resinsight-source'
$build = Join-Path $root 'build-resinsight'
$logs = Join-Path $root 'build-logs'
$QtRoot = (Resolve-Path $QtRoot).Path

function Invoke-Native {
    param([string] $Program, [string[]] $Arguments, [string] $Log)
    & $Program @Arguments 2>&1 | Tee-Object -FilePath $Log
    if ($LASTEXITCODE -ne 0) {
        throw "$Program exited with code $LASTEXITCODE. See $Log"
    }
}

if (!(Test-Path (Join-Path $QtRoot 'lib/cmake/Qt6/Qt6Config.cmake')) -or !(Test-Path (Join-Path $QtRoot 'lib/cmake/Qt6Svg/Qt6SvgConfig.cmake')) -or !(Test-Path (Join-Path $QtRoot 'lib/cmake/Qt6NetworkAuth/Qt6NetworkAuthConfig.cmake')) -or !(Test-Path (Join-Path $QtRoot 'lib/cmake/Qt6Qml/Qt6QmlConfig.cmake'))) {
    throw 'Select the Qt 6 MSVC x64 development SDK with SVG, NetworkAuth and QML (Windows CI baseline: Qt 6.10.1).'
}

New-Item -ItemType Directory -Force $build, $logs | Out-Null
$env:GIT_TERMINAL_PROMPT = '0'
$env:GIT_CONFIG_COUNT = '2'
$env:GIT_CONFIG_KEY_0 = 'http.sslVerify'
$env:GIT_CONFIG_VALUE_0 = 'true'
$env:GIT_CONFIG_KEY_1 = 'http.https://github.com.sslVerify'
$env:GIT_CONFIG_VALUE_1 = 'true'
if ($InitializeSources) {
    Invoke-Native git @('-C', $root, 'submodule', 'update', '--init', '--recursive') (Join-Path $logs 'resinsight-sources.log')
}
& (Join-Path $root 'patches/resinsight/Apply-Input.ps1')

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = if ($env:OPM_VISUAL_STUDIO_PATH) { $env:OPM_VISUAL_STUDIO_PATH } else { & $vswhere -latest -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath }
if (!$vs) { throw 'MSVC for x64 is required.' }
# vcvars64 is present in both the standalone Build Tools and full IDE.
$vcvars = Join-Path $vs 'VC/Auxiliary/Build/vcvars64.bat'
$rows = & cmd.exe /d /c ('"{0}" > nul 2>&1 && set' -f $vcvars)
if ($LASTEXITCODE -ne 0) { throw 'Could not load the MSVC x64 environment.' }
foreach ($row in $rows) {
    if ($row -match '^([^=]+)=(.*)$') {
        [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
    }
}
if ($env:OPM_WINDOWS_TOOL_PATH) { $env:PATH = "$env:OPM_WINDOWS_TOOL_PATH;$env:PATH" }
$ninja = if ($env:OPM_WINDOWS_TOOL_PATH) { (Get-Command ninja -ErrorAction Stop).Source } else { Join-Path $vs 'Common7/IDE/CommonExtensions/Microsoft/CMake/Ninja/ninja.exe' }
if (!(Test-Path $ninja)) { $ninja = (Get-Command ninja -ErrorAction Stop).Source }

$vcpkg = Join-Path $source 'ThirdParty/vcpkg'
$cache = Join-Path $root 'build-cache/vcpkg'
$downloadCache = Join-Path $root 'downloads/vcpkg'
# Keep generated source paths short enough for MSVC (gRPC includes nested generated C files).
$portBuildTrees = Join-Path $root 'build-vcpkg/t'
$portPackages = Join-Path $root 'build-vcpkg/p'
New-Item -ItemType Directory -Force $cache, $downloadCache, $portBuildTrees, $portPackages | Out-Null
$env:VCPKG_BINARY_SOURCES = "clear;files,$cache,readwrite"
$env:VCPKG_DOWNLOADS = $downloadCache
$env:VCPKG_MAX_CONCURRENCY = "$Jobs"
$env:VCPKG_DISABLE_METRICS = '1'
$env:PATH = "$(Join-Path $QtRoot 'bin');$env:PATH"

Push-Location $source
try {
    if ($Stage -ne 'Build') {
        if (!(Test-Path (Join-Path $vcpkg 'vcpkg.exe'))) {
            Invoke-Native (Join-Path $vcpkg 'bootstrap-vcpkg.bat') @('-disableMetrics') (Join-Path $logs 'resinsight-vcpkg-bootstrap.log')
        }
        $python = (Get-Command python -ErrorAction Stop).Source
        # CMake invokes grpc_tools.protoc even during configuration. Prepare
        # the pinned generator before configuring a freshly installed Python.
        $lock = Get-Content -Raw (Join-Path $root 'upstream.lock.json') | ConvertFrom-Json
        $grpcTools = $lock.resinsight_source_build_validation.grpcio_tools
        if (!$grpcTools) { throw "The Python gRPC generator version is missing from upstream.lock.json." }
        Invoke-Native $python @('-m', 'pip', 'install', "grpcio-tools==$grpcTools") (Join-Path $logs 'resinsight-python-dependencies.log')
        $options = @(
            '-S', $source, '-B', $build, '-G', 'Ninja',
            "-DCMAKE_MAKE_PROGRAM=$ninja",
            "-DCMAKE_PREFIX_PATH=$QtRoot",
            "-DCMAKE_TOOLCHAIN_FILE=$(Join-Path $vcpkg 'scripts/buildsystems/vcpkg.cmake')",
            "-DCMAKE_INSTALL_PREFIX=$(Join-Path $build 'install')",
            '-DCMAKE_BUILD_TYPE=Release',
            '-DCMAKE_POLICY_VERSION_MINIMUM=3.5',
            '-DVCPKG_TARGET_TRIPLET=x64-windows-release',
            '-DVCPKG_HOST_TRIPLET=x64-windows-release',
            "-DVCPKG_INSTALL_OPTIONS=--disable-metrics;--clean-after-build;--x-buildtrees-root=$portBuildTrees;--x-packages-root=$portPackages",
            '-DRESINSIGHT_UPDATE_SUBMODULES=OFF',
            '-DRESINSIGHT_INCLUDE_APPLICATION_UNIT_TESTS=OFF',
            '-DRESINSIGHT_INCLUDE_APPFWK_TESTS=OFF',
            '-DRESINSIGHT_ENABLE_UNITY_BUILD=OFF',
            '-DRESINSIGHT_ENABLE_PRECOMPILED_HEADERS=ON',
            '-DRESINSIGHT_ENABLE_GRPC=ON',
            "-DRESINSIGHT_GRPC_PYTHON_EXECUTABLE=$python",
            '-DRESINSIGHT_GRPC_DOWNLOAD_PYTHON_MODULE=ON',
            '-DRESINSIGHT_ENABLE_HDF5=OFF'
        )
        Invoke-Native cmake $options (Join-Path $logs 'resinsight-configure.log')
    }
    if ($Stage -ne 'Configure') {
        # Compile the actual ResInsight bridge first, before the larger application build.
        $bridge = @(& $ninja -C $build -t targets all | Where-Object { $_ -match 'InputResInsight\.cpp\.obj: ' })
        if ($LASTEXITCODE -ne 0 -or $bridge.Count -ne 1) {
            throw 'The configured build does not expose a unique InputResInsight object target.'
        }
        $bridgeTarget = ($bridge[0] -split ': ', 2)[0]
        Invoke-Native cmake @('--build', $build, '--target', $bridgeTarget, '--parallel', "$Jobs") (Join-Path $logs 'resinsight-input-bridge.log')
        Invoke-Native cmake @('--build', $build, '--target', 'install', '--parallel', "$Jobs") (Join-Path $logs 'resinsight-build.log')
    }
} finally {
    Pop-Location
}
