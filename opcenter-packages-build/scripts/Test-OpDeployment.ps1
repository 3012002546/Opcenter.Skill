#requires -Version 5.1
# Recheck a completed rollout without starting a build or changing a running solution.
[CmdletBinding()]
param([string]$Profile,[string]$Root,[string]$App,[object[]]$Packages=@(),[string]$ExpectedHash)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'OpSite.ps1')
. (Join-Path $PSScriptRoot 'UiModules.ps1')
$site=Get-OpSite $Profile $Root $ExpectedHash
$c=$site.Config
$envCheck=& (Join-Path $PSScriptRoot 'Test-OpEnvironment.ps1') -Profile $site.Path -Root $site.Root -App $App -Packages $Packages -ExpectedHash $site.Hash
$verifiedUi=@()
foreach ($target in $envCheck.UiTargets) {
    Assert-OpUiMenu (Read-OpUiManifest $c $envCheck.Version $target) $target
    $folder=Join-Path $env:SITUnifiedSystemData "Deploy\UI\Apps\$($target.plant)\$($c.activeSolution).$($target.uiApp)"
    $states=Get-Content -LiteralPath (Join-Path $folder 'allStates.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($states | Where-Object { $_.id -ceq $target.screen -and $_.module -ceq $target.module }).Count -ne 1) {
        throw "Deployed UI state missing or ambiguous: $($target.screen)"
    }
    $verifiedUi+=$target
}
$status=$null
if ($c.healthUrl) {
    $status=Test-OpHttpStatus $c.healthUrl
    if ($status -lt 200 -or $status -ge 300) { throw "Health check returned HTTP $status." }
}
$verified=@()
foreach ($field in $c.columns) {
    $sql='SELECT COUNT(*) FROM sys.tables t JOIN sys.columns c ON c.object_id=t.object_id
          WHERE SCHEMA_NAME(t.schema_id)=@schema AND t.name=@table AND c.name=@column'
    $n=Invoke-OpSiteSql $field.database $sql @{schema=$field.schema;table=$field.table;column=$field.column}
    $key="$($field.database).$($field.schema).$($field.table).$($field.column)"
    if ($n -ne 1) { throw "Column not verified: $key" }
    $verified+=$key
}
[pscustomobject]@{Environment=$envCheck;HttpStatus=$status;VerifiedColumns=$verified;VerifiedUi=$verifiedUi;ConfiguredChecks='Passed'
    RuntimeVerification='Pending';Pending='Confirm runtime application version and authorized business access.'}
