# Apply the integration patches to the pinned ResInsight checkout before configuring it.
param()
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$source = Join-Path $root 'resinsight-source'
$opmSource = Join-Path $source 'ThirdParty/custom-opm-common/opm-common'
$lock = Get-Content -Raw (Join-Path $root 'upstream.lock.json') | ConvertFrom-Json
$revision = git -C $source rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $revision -ne $lock.resinsight.commit) {
    throw 'Initialize the pinned ResInsight submodule before applying the integration.'
}
$opmRevision = git -C $opmSource rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $opmRevision -ne $lock.resinsight.opm_common_commit) {
    throw 'Initialize the pinned ResInsight opm-common submodule before applying the integration.'
}

function Apply-IntegrationPatch {
    param([string] $Checkout, [string] $Name)
    $patch = Join-Path $PSScriptRoot $Name
    git -C $Checkout apply --reverse --check $patch 2>$null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "$Name is already applied."
        return
    }
    git -C $Checkout apply --check $patch
    if ($LASTEXITCODE -ne 0) { throw "$Name conflicts with the working tree: $Checkout" }
    git -C $Checkout apply $patch
    if ($LASTEXITCODE -ne 0) { throw "Could not apply $Name." }
    Write-Host "Applied $Name to the pinned checkout."
}

Apply-IntegrationPatch $source 'input-workspace.patch'
Apply-IntegrationPatch $source 'coreflood-qml.patch'
Apply-IntegrationPatch $source 'bundled-flow.patch'
Apply-IntegrationPatch $opmSource 'deck-roundtrip-precision.patch'
