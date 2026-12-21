# SPDX-License-Identifier: GPL-3.0-or-later

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $QtRoot,
    [ValidateRange(1, 16)]
    [int] $GuiJobs = 5,
    [ValidateRange(1, 16)]
    [int] $FlowJobs = 4,
    [ValidateRange(1, 16)]
    [int] $DependencyJobs = 5
)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'Build-ResInsight.ps1') -QtRoot $QtRoot -Jobs $GuiJobs -InitializeSources
& (Join-Path $PSScriptRoot 'Build-Flow.ps1') -Jobs $FlowJobs -DependencyJobs $DependencyJobs
& (Join-Path $PSScriptRoot 'Stage-Integrated.ps1')
