#requires -Version 5.1
# Offline regression. With -Solution, copy only the target project definitions.
[CmdletBinding()]
param([string]$Solution)
$ErrorActionPreference='Stop'
$test=Join-Path $PSScriptRoot 'Test-OpProjectSetup.ps1'
$repair=Join-Path $PSScriptRoot 'Repair-OpProjectSetup.ps1'
$build=Join-Path $PSScriptRoot 'Build-OpSolution.ps1'
$publish=Join-Path $PSScriptRoot 'Publish-OpApplication.ps1'
. (Join-Path $PSScriptRoot 'Engineering.ps1')
$work=Join-Path ([IO.Path]::GetTempPath()) ('op-plan-'+[guid]::NewGuid().ToString('N'))
$fixture=New-Item -Path $work -ItemType Directory -ErrorAction Stop
$old=$env:SITUnifiedSystemData
try {
    . (Join-Path $PSScriptRoot 'OpSite.ps1')
    $paths=[Collections.Generic.List[string]]::new()
    foreach ($fail in $false,$true) {
        try {
            Invoke-OpTemporaryScript -Body {
                param($paths,$fail)
                $paths.Add($PSCommandPath)
                if ($fail) { throw 'Synthetic diagnostic failure' }
            } -ArgumentList @($paths,$fail)
        } catch { if (!$fail -or $_.Exception.Message -ne 'Synthetic diagnostic failure') { throw } }
    }
    if ($paths.Count -ne 2 -or ($paths | Where-Object { Test-Path -LiteralPath $_ })) { throw 'Temporary script cleanup failed.' }
    Write-Output 'PASS temporary script cleaned on success and failure'
    if(!$Solution){
        . (Join-Path $PSScriptRoot 'OfflineFixture.ps1')
        $Solution=Join-Path $work 'input/SampleApp.sln'
        New-OpTestSolution -Path $Solution -Kind Project -Block CatalogUI -Uninitialized
    }
    $source=Get-Item -LiteralPath $Solution
    $src=$source.DirectoryName+[IO.Path]::DirectorySeparatorChar
    foreach ($f in Get-ChildItem -LiteralPath $source.DirectoryName -File -Recurse) {
        if ($f.Extension -notin '.sln','.iproj','.pmproj','.umproj','.csproj','.reference') { continue }
        $dest=Join-Path $work $f.FullName.Substring($src.Length)
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        [IO.File]::Copy($f.FullName,$dest)
    }
    $copy=Join-Path $work $source.Name
    $env:SITUnifiedSystemData=$work
    $a=& $test $copy -Detailed
    if (!$a.CopyToEngineering.Repairable -or !$a.Installer.StartsWith($work+'\',[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Choose a standard saved solution with a single local Installer.'
    }
    $original=(Get-FileHash $a.Installer).Hash
    $null=& $repair $copy -EngineeringCopy Disable
    if ((Get-FileHash $a.Installer).Hash -ne $original) { throw 'Preview modified project' }
    foreach ($setting in 'Disable','Enable') {
        $r=& $repair $copy -EngineeringCopy $setting -Apply
        if (($r.CopyToEngineering.Stored -eq 'True') -ne ($setting -eq 'Enable')) { throw 'Wrong persisted value' }
        if ((& $repair $copy -EngineeringCopy $setting -Apply).Status -ne 'Unchanged') { throw 'Not idempotent' }
    }
    $plain=& $build $copy -PlanOnly
    $p=& $build $copy -PlanOnly -PublishTags $source.BaseName
    if ($plain.EffectiveAutoDeployPackage -or !$p.EffectiveAutoDeployPackage -or
        $plain.Arguments -notcontains '/p:AutoDeployPackage=false' -or $p.Arguments -notcontains '/p:AutoDeployPackage=true') { throw 'Wrong publish override' }
    $profile=Get-Content (Join-Path $PSScriptRoot '../assets/release.example.json') -Raw | ConvertFrom-Json
    $profile.scope='Deploy'
    $profile.updateDatabase=$true
    $path=Join-Path $work 'plan.json'
    $profile | ConvertTo-Json | Set-Content -Encoding UTF8 $path
    $plan=& $publish -Profile $path -Bin $work
    if ($plan.Applied -or ($plan.Steps.Operation -join ',') -ne 'reloadapp,buildsolutionpackage,stop,deploy,updatedb,start') { throw 'Unsafe rollout plan' }
    $file=Join-Path $work 'existing.zip'
    [IO.File]::WriteAllText($file,'test')
    $refused=$false
    try { Backup-OpPackage -Path $file } catch { $refused=$_.Exception.Message -like '*Explicit replacement*' }
    if (!$refused) { throw 'Replacement was not blocked' }
    $plain=Backup-OpPackage -Path $file -AllowReplace
    if ($plain -or (Get-ChildItem -LiteralPath $work -Filter 'existing.zip.*.bak')) { throw 'Replacement implicitly created a backup' }
    $refused=$false
    try { Backup-OpPackage -Path $file -BackupPackage } catch { $refused=$_.Exception.Message -like '*Explicit replacement*' }
    if (!$refused) { throw 'Backup request authorized replacement' }
    $saved=Backup-OpPackage -Path $file -AllowReplace -BackupPackage
    if ((Get-FileHash $saved).Hash -ne (Get-FileHash $file).Hash) { throw 'Backup failure' }
    "PASS preview, repair, idempotence, publish scope, opt-in ZIP backup, rollout plan."
} finally {
    $env:SITUnifiedSystemData=$old
    $expected=Join-Path ([IO.Path]::GetTempPath()) $fixture.Name
    if ($fixture.Name -match '^op-plan-[a-f0-9]{32}$' -and $fixture.FullName -eq [IO.Path]::GetFullPath($expected) -and
        !((Get-Item -LiteralPath $fixture.FullName).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
    }
}
