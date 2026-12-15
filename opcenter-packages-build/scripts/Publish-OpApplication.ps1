#requires -Version 5.1
<#
.SYNOPSIS
Plan one existing OP application reload and optional solution rollout. Never registers new applications.
#>
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [Parameter(Mandatory)][string]$Profile,
    [string]$Bin=$env:SITUnifiedVSToolingPlatformBin,
    [string]$SystemData=$env:SITUnifiedSystemData,
    [switch]$Apply
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Engineering.ps1')
$c=Get-Content -LiteralPath $Profile -Raw -Encoding UTF8 | ConvertFrom-Json
if ($c.kind -notin 'Project','ExtendedProject' -or $c.name -notmatch '^[\w.-]+$' -or
    $c.version -notmatch '^\d{2}\.\d{2}\.\d{2}$' -or $c.sha256 -notmatch '^[A-Fa-f0-9]{64}$' -or
    $c.machine -notmatch '^[\w.-]+$' -or $c.scope -notin 'Reload','BuildPackage','Deploy') {
    throw 'Invalid machine, scope, App identity, version or SHA-256. Library is not a runtime App.'
}
if (!$Bin -or !$SystemData) { throw 'Specify OP Bin and SystemData on the target machine.' }
$folder=if ($c.kind -eq 'Project') { 'Projects' } else { 'ExtensionProjects' }
$file=Join-Path $SystemData "Engineering\Packages\$folder\$($c.name)V$($c.version).zip"
$reload=if ($c.kind -eq 'Project') { 'reloadapp' } else { 'reloadextensionapp' }
$conf=Join-Path $Bin 'SITUASolutionConf.exe'
$admin=Join-Path $Bin 'SITUASolutionAdmin.exe'
$steps=@()
function New-OpStep($tool,$operation,$extra) {
    [pscustomobject]@{ Tool=$tool; Operation=$operation; Arguments=@("--cmd=$operation") + @($extra) }
}
$steps+=New-OpStep $conf $reload @("--app-name=$($c.name)")
if ($c.scope -in 'BuildPackage','Deploy') { $steps+=New-OpStep $conf 'buildsolutionpackage' @() }
if ($c.scope -eq 'Deploy') {
    if ($c.targetHost -notmatch '^[\w.-]+$' -or $c.updateDatabase -isnot [bool] -or
        $c.plant -notmatch '^[\w.-]+$') { throw 'Specify one targetHost, plant and boolean updateDatabase.' }
    $argsForHost=@("--hostname=$($c.targetHost)","--plant-id=$($c.plant)")
    $ops=@('stop','deploy')
    if ($c.updateDatabase) { $ops+='updatedb' }
    $ops+='start'
    foreach ($op in $ops) { $steps+=New-OpStep $admin $op $argsForHost }
}
[pscustomobject]@{ Machine=$c.machine; Scope=$c.scope; Package=$file; ExpectedHash=$c.sha256; Steps=$steps; Applied=$false }
if (!$Apply) { return }
if ($c.machine -ne $env:COMPUTERNAME -or !$env:SITUnifiedSystemData -or !$env:SITUnifiedVSToolingPlatformBin -or
    (Get-Item -LiteralPath $Bin).FullName -ne (Get-Item -LiteralPath $env:SITUnifiedVSToolingPlatformBin).FullName -or
    (Get-Item -LiteralPath $SystemData).FullName -ne (Get-Item -LiteralPath $env:SITUnifiedSystemData).FullName) {
    throw 'Machine or OP installation mismatch.'
}
if ($c.kind -eq 'ExtendedProject' -and ($c.extensionAppNameVerified -isnot [bool] -or !$c.extensionAppNameVerified)) {
    throw 'Confirm the extension reload name option against the installed CLI before applying.'
}
if ($c.sha256 -match '^0+$') { throw 'Specify a real package hash.' }
foreach ($step in $steps) {
    if (!(Test-Path -LiteralPath $step.Tool -PathType Leaf)) { throw "Missing $($step.Tool)" }
}
if ((Test-OpArtifact $file $c.name $c.version $c.kind) -ne $c.sha256) { throw 'Unexpected Engineering package.' }
$target="$($c.machine) / $($c.name) V$($c.version) / $($c.targetHost) / $($c.plant)"
if (!$PSCmdlet.ShouldProcess($target,($steps.Operation -join ' -> '))) { return }
Push-Location -LiteralPath $Bin
try {
    foreach ($step in $steps) {
        if ((Get-FileHash -LiteralPath $file).Hash -ne $c.sha256) { throw 'Package changed after preflight.' }
        $arguments=$step.Arguments
        & $step.Tool @arguments
        if ($LASTEXITCODE -ne 0) { throw "$($step.Operation) failed ($LASTEXITCODE). No further steps executed. Check service and database state." }
        [pscustomobject]@{ Operation=$step.Operation; ExitCode=0 }
    }
    [pscustomobject]@{ Applied=$true; Scope=$c.scope; RuntimeVerification='Pending' }
} finally { Pop-Location }
