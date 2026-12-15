#requires -Version 5.1
<#
.SYNOPSIS
Exercise rollout with synthetic project metadata, ZIPs and simulated processes.
#>
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'OfflineFixture.ps1')
$dir=Join-Path ([IO.Path]::GetTempPath()) ('op-update-'+[guid]::NewGuid().ToString('N'))
$work=New-Item -Path $dir -ItemType Directory
$oldProfile=$env:OP_SOLUTION_PROFILE
$oldBin=$env:SITUnifiedVSToolingPlatformBin
$oldData=$env:SITUnifiedSystemData
$cwd=(Get-Location).Path
$invocations=[Collections.Generic.List[string]]::new()
$state=@{Fail='';BadBuild=$false;Mutation=$false}
$planScript=Join-Path $PSScriptRoot 'Build-OpSolution.ps1'
function Assert-OpFailure([scriptblock]$Action,[string]$Message) {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Message) { throw }
        return
    }
    throw "Expected failure: $Message"
}
# This function is scoped to the isolated test. Files named .exe are empty sentinels.
function Start-OpFixtureProcess {
    [CmdletBinding()]
    param($FilePath,$WorkingDirectory,[string[]]$ArgumentList,$WindowStyle,[switch]$Wait,[switch]$PassThru)
    if ($WorkingDirectory -ne $dir -or (Get-Location).Path -ne $dir -or
        $WindowStyle -ne 'Hidden' -or !$Wait -or !$PassThru) { throw 'Unexpected process configuration' }
    $cmd=$ArgumentList[1]
    $invocations.Add(((Split-Path $FilePath -Leaf)+' '+($ArgumentList -join ' ')))
    if ($state.Mutation) { [IO.File]::AppendAllText($testPackage,'changed') }
    if ($state.Fail -eq 'launch') { throw 'synthetic launch failure' }
    $exitCode=if ($state.Fail -eq $cmd) { 6 } else { 0 }
    if ($cmd -eq 'adduimodules' -and !$exitCode) {
        if (($ArgumentList -join ' ') -cne '-command adduimodules -uiapp-name=Desk -uiapp-module=Demo.Catalog -plant-id=TestPlant') {
            throw 'Unexpected UI association scope'
        }
        $uiDoc=Get-Content -LiteralPath $fixtureUi -Raw | ConvertFrom-Json
        $uiDoc.modules+=@('Demo.Catalog')
        if ($state.Extra) { $uiDoc.modules+=@('Unrelated') }
        $uiDoc.menu+=@(@{id='home.catalog';contents=@(@{id='home.catalog.list';display=$true;appDisplay=$true})})
        $uiDoc | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $fixtureUi -Encoding UTF8
    }
    $proc=[pscustomobject]@{ExitCode=$exitCode}
    $proc | Add-Member ScriptMethod Dispose {}
    $proc
}
try {
    $env:SITUnifiedVSToolingPlatformBin=$dir
    $env:SITUnifiedSystemData=$dir
    foreach ($name in 'SITUASolutionConf.exe','SITUASolutionAdmin.exe') {
        [IO.File]::WriteAllBytes((Join-Path $dir $name),[byte[]]@())
    }
    foreach ($name in 'Update-OpSolution.ps1','Engineering.ps1','OpSite.ps1','UiModules.ps1','Test-OpEnvironment.ps1','Test-OpDeployment.ps1','Backup-OpSolution.ps1') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $dir
    }
    $backupEntry=Join-Path $dir 'Backup-OpSolution.ps1'
    $verifyEntry=Join-Path $dir 'Test-OpDeployment.ps1'
    $mockSite=Join-Path $dir 'OpSite.ps1'
    $testState=@{Info='Solution OfflineFixture version 01.00.00';Status=200;Count=1;Service='Running';Busy=$false;Backups=0;Folder=$dir}
    # Remove all real network, SQL and process accessors from the isolated copy.
    $common=[IO.File]::ReadAllText($mockSite)
    $common=$common.Substring(0,$common.IndexOf('function Read-OpSolutionInfo'))
    $doubles=@'
function Read-OpSolutionInfo { $testState.Info }
function Get-Process { if ($testState.Busy) { 'Busy' } }
function Get-Service { [pscustomobject]@{Status=$testState.Service} }
function Test-OpHttpStatus { $testState.Status }
function Invoke-OpSiteSql {
    param($Database,$Query,$Values,$Timeout)
    if ($Query -like '*InstanceDefaultBackupPath*') { return $testState.Folder }
    if ($Query -like 'BACKUP DATABASE*') {
        $testState.Backups++
        if ($Query -notmatch 'COPY_ONLY, CHECKSUM' -or $Values.db -ne 'SampleDb' -or
            (Split-Path $Values.path) -ne $testState.Folder) { throw 'Invalid SQL scope' }
        [IO.File]::WriteAllText($Values.path,'fixture')
        return
    }
    if ($Query -like 'RESTORE VERIFYONLY*') { $testState.Backups++; return }
    if ($Query -like '*ProjectDefinition*' -and $Values.app -ne 'Example.Manufacturing.CatalogUI') { throw 'Wrong registration' }
    $testState.Count
}
'@
    [IO.File]::WriteAllText($mockSite,$common+$doubles,[Text.UTF8Encoding]::new($true))
    $backupSource=[IO.File]::ReadAllText($backupEntry)
    $native=$backupSource.IndexOf('        $output=&')
    $after=$backupSource.IndexOf('    } finally { Pop-Location }')
    $fake="        [IO.File]::Copy("+'$testPackage,$file,$false)'+[Environment]::NewLine
    [IO.File]::WriteAllText($backupEntry,$backupSource.Substring(0,$native)+$fake+$backupSource.Substring($after),[Text.UTF8Encoding]::new($true))
    $update=Join-Path $dir 'Update-OpSolution.ps1'
    # Bind only the process call site in the temporary copy to the local test double.
    $source=[IO.File]::ReadAllText($update)
    if ([regex]::Matches($source,'Start-Process -FilePath').Count -ne 1) { throw 'Review OP process call sites.' }
    [IO.File]::WriteAllText($update,$source.Replace('Start-Process -FilePath','Start-OpFixtureProcess -FilePath'),[Text.UTF8Encoding]::new($true))
    $cfg=Get-Content (Join-Path $PSScriptRoot '../assets/solution.example.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $base=Join-Path $dir 'source'
    $examples=@(
        @('Library','Catalog'), @('Project','CatalogUI'),
        @('Project','ReviewUI'), @('ExtendedProject','CatalogExtension')
    )
    if ($cfg.solutions.Count -ne $examples.Count) { throw 'Review sample profile' }
    for ($i=0; $i -lt $examples.Count; $i++) {
        $path=[IO.Path]::GetFullPath((Join-Path $base $cfg.solutions[$i]))
        if (!$path.StartsWith($base+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid sample path' }
        New-OpTestSolution -Path $path -Kind $examples[$i][0] -Block $examples[$i][1]
    }
    $cfg.machine=$env:COMPUTERNAME
    $cfg.activeSolution='OfflineFixture'
    if ('rollback' -in $cfg.PSObject.Properties.Name) { throw 'Default profile should omit recovery points' }
    $profileFile=Join-Path $dir 'fixture.json'
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    $tags=@('SampleExtension','SampleApp','SampleLibrary','SampleReviewApp')
    $opts=@{Root=$base;Profile=$profileFile;Include=$tags;WarningAction='SilentlyContinue'}
    # Use real plan parsing. Replace only the build entry in the test copy, never launch MSBuild.
    @'
[CmdletBinding()]
param([string[]]$Solution,$Target,$Configuration,$Platform,$VSVersion,[switch]$PublishToEngineering,
    [switch]$AllowReplace,[switch]$BackupPackage,[switch]$PlanOnly)
if ($PlanOnly) { & $planScript @PSBoundParameters; return }
if (!$PublishToEngineering -or $Target -ne 'Rebuild' -or $Platform -ne 'Any CPU') { throw 'Wrong build mode' }
if ($BackupPackage) { throw 'Unexpected backup during deployment' }
$invocations.Add('build '+($packages.Tag -join ','))
foreach ($item in $packages) {
    [pscustomobject]@{Tag=$item.Tag;Success=$true;ExitCode=0;RestoreExitCode=0;EngineeringVerified=(!$state.BadBuild)
        EngineeringZip=$item.EngineeringZip;SHA256=(Get-FileHash -LiteralPath $item.EngineeringZip).Hash}
}
'@ | Set-Content -LiteralPath (Join-Path $dir 'Build-OpSolution.ps1') -Encoding UTF8
    $plan=& $update @opts -Exclude SampleApp
    $buildLine='build SampleLibrary,SampleApp,SampleReviewApp,SampleExtension'
    if ($plan.Applied -or $invocations.Count -or ('build '+($plan.Packages.Tag -join ',')) -cne $buildLine) {
        throw 'Plan, Include priority or build order mismatch'
    }
    $expected=@(
        'SITUASolutionConf.exe -command reloadextensionapp -app-name=Example.Manufacturing.CatalogExtension'
        'SITUASolutionConf.exe -command reloadapp -app-name=Example.Manufacturing.CatalogUI'
        'SITUASolutionConf.exe -command reloadapp -app-name=Example.Manufacturing.ReviewUI'
        'SITUASolutionConf.exe -command buildsolutionpackage'
        'SITUASolutionAdmin.exe -command stop -timeout=3600'
        'SITUASolutionAdmin.exe -command deploy -timeout=3600'
        'SITUASolutionAdmin.exe -command updatedb -timeout=3600'
        'SITUASolutionAdmin.exe -command start -timeout=3600'
    )
    $actual=@($plan.Steps | ForEach-Object { $_.Tool+' '+($_.Arguments -join ' ') })
    if (($actual -join '|') -cne ($expected -join '|')) { throw 'Wrong reload order, argument or solution tail' }
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -Include Typo } 'Unknown solution tag'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -Include SampleLibrary -WarningAction SilentlyContinue } 'Library cannot'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base } 'Choose exactly one'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -Include @() } 'Empty Include'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -App '' } 'exactly one App'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -App Sample -Full } 'Choose exactly one'
    Assert-OpFailure { & $update -Profile $profileFile -Root $base -App Sample } 'Unknown solution tag'
    $cfg.solutions=@($cfg.solutions | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -in $tags })
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    $whole=& $update -Profile $profileFile -Root $base -Full -WarningAction SilentlyContinue
    $single=@{Profile=$profileFile;Root=$base;App='SampleApp';WarningAction='SilentlyContinue'}
    $plain=& $update @single -AllowReplace
    $requested=& $update @single -AllowReplace -BackupPackage
    if ($whole.BackupPackage -or ($whole.Packages | Where-Object BackupRequested) -or
        $plain.BackupPackage -or $plain.Packages[0].BackupRequested -or
        !$requested.BackupPackage -or !$requested.Packages[0].BackupRequested) { throw 'Backup scope mismatch' }
    Assert-OpFailure { & $update @single -BackupPackage } 'requires separate -AllowReplace'
    Write-Output 'PASS full and single releases default to no backup, explicit ZIP backup is independent of replacement'
    if ($whole.Packages.Count -ne 4 -or ($whole.Steps.Tag -join ',') -cne ($plan.Steps.Tag -join ',')) {
        throw 'Full profile order mismatch'
    }
    Write-Output 'PASS full release, selectors, empty and mixed scope rejection, Library guard, exact Admin tail'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $known=@{}
    function New-OpFixtureZip($pkg) {
        $dest=$pkg.EngineeringZip
        if (!$dest.StartsWith($dir+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe fixture path' }
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        $archive=[IO.Compression.ZipFile]::Open($dest,'Create')
        try {
            $writer=[IO.StreamWriter]::new($archive.CreateEntry('Manifest.xml').Open())
            try {
                $writer.Write("<projectmanifest><header><name>$($pkg.PackageName)</name><version>$($pkg.PackageVersion)</version><type>$($pkg.PackageKind)</type></header></projectmanifest>")
            } finally { $writer.Dispose() }
        } finally { $archive.Dispose() }
        $known[$pkg.Tag]=(Get-FileHash -LiteralPath $dest).Hash
    }
    foreach ($pkg in $plan.Packages) { New-OpFixtureZip $pkg }
    $cfg | Add-Member NoteProperty engineeringHashes $known
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    Assert-OpFailure { & $update @opts -Apply } 'Existing package'
    $null=& $update @opts -Apply -AllowReplace -WhatIf
    if ($invocations.Count) { throw 'Unsafe preflight' }
    $state.BadBuild=$true
    Assert-OpFailure { & $update @opts -Apply -AllowReplace } 'Unverified build'
    if ($invocations.Count -ne 1 -or $invocations[0] -cne $buildLine) { throw 'Reload after failed build' }
    $state.BadBuild=$false
    $invocations.Clear()
    $success=@(& $update @opts -Apply -AllowReplace)
    if (($invocations -join '|') -cne ((@($buildLine)+$expected) -join '|') -or
        !$success[-1].Applied -or $success[-1].RuntimeVerification -ne 'Pending') { throw 'Wrong rollout sequence or status' }
    Write-Output 'PASS WhatIf, same-version guard, build failure, verified Engineering then one complete deployment (simulated)'
    $invocations.Clear()
    foreach ($index in 0,1) {
        $one=$tags[$index]
        $invocations.Clear()
        $single=@(& $update -Profile $profileFile -Root $base -App $one -UseEngineering -Apply)
        $only=@($expected[$index])+$expected[3..7]
        if (($invocations -join '|') -cne ($only -join '|') -or !$single[-1].Applied -or
            $single[0].Packages.Count -ne 1 -or $single[0].Packages[0].Tag -cne $one) { throw "Single App mismatch: $one" }
        $invocations.Clear()
        $null=& $update -Profile $profileFile -Root $base -App $one -Apply -AllowReplace
        if (($invocations -join '|') -cne ((@("build $one")+$only) -join '|')) { throw "Unrelated App built: $one" }
        Write-Output "PASS $one only, one reload then buildsolutionpackage, stop, deploy, updatedb, start"
    }
    $testPackage=$plan.Packages[1].EngineeringZip
    $env:OP_SOLUTION_PROFILE=$profileFile
    $cfg.root='source'
    $cfg | Add-Member NoteProperty healthUrl 'https://example.invalid/health'
    $cfg | Add-Member NoteProperty services @('SampleService')
    $cfg | Add-Member NoteProperty engineeringDatabase 'SampleEngineering'
    $cfg | Add-Member NoteProperty columns @(@{database='SampleDb';schema='dbo';table='Sample';column='Code'})
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    $invocations.Clear()
    $testState.Busy=$true
    Assert-OpFailure { & $update -App SampleApp -UseEngineering -Apply } 'Another OP'
    $testState.Busy=$false
    $testState.Info='Solution OfflineFixtureOther version 01.00.00'
    Assert-OpFailure { & $update -App SampleApp -UseEngineering -Apply } 'confirm active'
    $testState.Info='Solution OfflineFixture version 01.00.00'
    $testState.Count=0
    Assert-OpFailure { & $update -App SampleApp -UseEngineering -Apply } 'registration'
    $testState.Count=1
    $testState.Service='Stopped'
    Assert-OpFailure { & $update -App SampleApp -UseEngineering -Apply } 'Stopped'
    $testState.Service='Running'
    if ($invocations.Count) { throw 'Applied before preflight' }
    $testState.Status=401
    Assert-OpFailure { & $update -App SampleApp -UseEngineering -Apply } 'already applied.*401'
    if ($invocations.Count -ne 6) { throw 'Postflight ran before completion or repeated release' }
    $testState.Status=200
    $testState.Count=0
    Assert-OpFailure { & $verifyEntry } 'Column not verified'
    $testState.Count=1
    $checked=& $verifyEntry -App SampleApp
    if ($checked.Environment.Version -ne '01.00.00' -or $checked.HttpStatus -ne 200 -or
        $checked.VerifiedColumns.Count -ne 1 -or $checked.Environment.Registered.Count -ne 1 -or
        $invocations.Count -ne 6 -or $testState.Backups) { throw 'Recheck failed' }
    Assert-OpFailure { & $backupEntry -Apply } 'explicit backup scope'
    Assert-OpFailure { & $backupEntry -Database 'master' -Apply } 'Invalid or duplicate'
    $scope=@{PackageTag='SampleApp';Solution=$true;Database='SampleDb'}
    $null=& $backupEntry @scope
    $null=& $backupEntry @scope -Apply -WhatIf
    if ($testState.Backups -or (Get-ChildItem -LiteralPath $dir -Recurse -Filter '*.bak')) { throw 'Implicit backup' }
    $null=[IO.Directory]::CreateDirectory((Join-Path $dir 'Engineering\Packages\Solutions'))
    $saved=@(& $backupEntry @scope -Apply)
    if ($testState.Backups -ne 2 -or $saved.Count -ne 4 -or @($saved | Where-Object Verified).Count -ne 3 -or
        $invocations.Count -ne 6) { throw 'Explicit backup failed or deployed' }
    Write-Output 'PASS reusable profile, preflight, registration, HTTP 401, columns, verification-only retry, separate manual backup (all mocked)'
    $cfg.PSObject.Properties.Remove('engineeringDatabase')
    $known.SampleApp='a'*64
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    $invocations.Clear()
    Assert-OpFailure { & $update @opts -UseEngineering -Apply } 'hash mismatch'
    if ($invocations.Count) { throw 'Ran with wrong hash' }
    $testPackage=$plan.Packages[1].EngineeringZip
    $known.SampleApp=(Get-FileHash -LiteralPath $testPackage).Hash
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    foreach ($fault in 'launch','reloadextensionapp','reloadapp','buildsolutionpackage','stop','deploy','updatedb','start') {
        $invocations.Clear()
        $state.Fail=$fault
        $expectedError=if ($fault -eq 'updatedb') { 'ExitCode=6.*Not run: start.*30404' } else { 'ExitCode=6|synthetic launch failure' }
        Assert-OpFailure { & $update @opts -UseEngineering -Apply } $expectedError
        $limit=if ($fault -eq 'launch') { 1 } else { [array]::IndexOf($plan.Steps.Operation,$fault)+1 }
        if ($invocations.Count -ne $limit -or (Get-Location).Path -ne $cwd) { throw "Did not halt at $fault" }
    }
    $state.Fail=''
    $state.Mutation=$true
    $invocations.Clear()
    Assert-OpFailure { & $update @opts -UseEngineering -Apply } 'changed after validation'
    if ($invocations.Count -ne 1) { throw 'Continued after package change' }
    Write-Output 'PASS single App, stale and changed ZIP, launch failure, all seven OP operation failures, restored working directory'
    # Similar names must never expand the user's selection. Installer names intentionally differ.
    $state.Mutation=$false
    $candidates=@('SampleApp','SampleApp1','SampleApp2','SampleApp3')
    $cfg.solutions=@()
    foreach ($name in $candidates) {
        $relative="Parameterized\$name\$name.sln"
        New-OpTestSolution -Path (Join-Path $base $relative) -Kind Project -Block "Ui$name"
        $cfg.solutions+=$relative
    }
    $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $profileFile -Encoding UTF8
    $allApps=& $update -Include $candidates -WarningAction SilentlyContinue
    foreach ($pkg in $allApps.Packages) { New-OpFixtureZip $pkg }
    $invocations.Clear()
    Assert-OpFailure { & $update -App 'SampleApp*' -Apply } 'Unknown solution tag'
    Assert-OpFailure { & $update -App 'SampleApp4' -Apply } 'Unknown solution tag'
    foreach ($appName in $candidates) {
        $invocations.Clear()
        $result=@(& $update -App $appName -AllowReplace -Apply -WarningAction SilentlyContinue)
        if ($invocations.Count -ne 7 -or $invocations[0] -cne "build $appName" -or
            $invocations[1] -cne "SITUASolutionConf.exe -command reloadapp -app-name=Example.Manufacturing.Ui$appName" -or
            $result[0].Packages.Count -ne 1 -or !$result[-1].Applied) { throw "Incorrect parameter selection: $appName" }
    }
    $invocations.Clear()
    $appNames=@('SampleApp3','SampleApp1')
    $result=@(& $update -Include $appNames -AllowReplace -Apply -WarningAction SilentlyContinue)
    if ($invocations.Count -ne 8 -or $invocations[0] -cne 'build SampleApp1,SampleApp3' -or
        $invocations[1] -notlike '*UiSampleApp1' -or $invocations[2] -notlike '*UiSampleApp3' -or
        ($invocations[3..7] -join '|') -cne ($expected[3..7] -join '|')) { throw 'Multi-App scope drift' }
    Write-Output 'PASS four similar names, exact parameter selection, wildcard/unknown refusal, explicit subset and one shared rollout'
    $fixtureUi=Join-Path $dir 'Engineering\Solutions\OfflineFixture\01.00\UI\apps\TestPlant\OfflineFixture.Desk.json'
    $deployedUi=Join-Path $dir 'Deploy\UI\Apps\TestPlant\OfflineFixture.Desk\allStates.json'
    foreach ($file in $fixtureUi,$deployedUi) { $null=[IO.Directory]::CreateDirectory((Split-Path $file)) }
    $binding=@{tag='SampleApp';uiApp='Desk';plant='TestPlant';module='Demo.Catalog';screen='home.catalog.list'}
    $cfg | Add-Member NoteProperty uiModules @($binding)
    function Save-OpTestProfile { $cfg | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $profileFile -Encoding UTF8 }
    $runUi=@{Profile=$profileFile;App='SampleApp';AllowReplace=$true;WarningAction='SilentlyContinue'}
    $binding.uiApp='OfflineFixture.Desk'
    Save-OpTestProfile
    Assert-OpFailure { & $update @runUi } 'short name'
    $binding.uiApp='Desk'
    Save-OpTestProfile
    $invocations.Clear()
    $uiPlan=& $update @runUi
    $otherPlan=& $update -Profile $profileFile -App SampleApp1
    if ($uiPlan.Steps[1].Operation -ne 'adduimodules' -or $otherPlan.UiTargets.Count -ne 0) { throw 'Wrong UI scope' }
    Assert-OpFailure { & $update @runUi -Apply } 'Missing UI manifest'
    if ($invocations.Count) { throw 'Mutation before target check' }
    $initial='{"name":"OfflineFixture.Desk","modules":["Demo.Old"],"menu":[]}'
    Set-Content -LiteralPath $fixtureUi -Value $initial -Encoding UTF8
    Assert-OpFailure { & $update @runUi -Apply } 'Expected one module'
    if ($invocations.Count -ne 1) { throw 'Reload before source module check' }
    $archive=[IO.Compression.ZipFile]::Open($uiPlan.Packages[0].EngineeringZip,'Update')
    try {
        $writer=[IO.StreamWriter]::new($archive.CreateEntry('ui\modules\Demo.Catalog.json').Open())
        try { $writer.Write('{"name":"Demo.Catalog","states":[{"id":"home.catalog.list"}]}') } finally { $writer.Dispose() }
    } finally { $archive.Dispose() }
    $state.Fail='adduimodules'
    $invocations.Clear()
    Assert-OpFailure { & $update @runUi -Apply } 'Failed SampleApp / adduimodules'
    if ($invocations.Count -ne 3) { throw 'Continued after association failure' }
    $state.Fail=''
    $state.Extra=$true
    $invocations.Clear()
    Assert-OpFailure { & $update @runUi -Apply } 'Unexpected module changes'
    if ($invocations.Count -ne 3) { throw 'Continued with extra modules' }
    $state.Extra=$false
    Set-Content -LiteralPath $fixtureUi -Value $initial -Encoding UTF8
    $invocations.Clear()
    Set-Content -LiteralPath $deployedUi -Value '[]' -Encoding UTF8
    Assert-OpFailure { & $update @runUi -Apply } 'already applied.*Deployed UI state'
    if ($invocations.Count -ne 8 -or $invocations[1] -notmatch 'reloadapp' -or
        $invocations[2] -notmatch 'adduimodules' -or $invocations[3] -notmatch 'buildsolutionpackage') { throw 'UI sequence mismatch' }
    Set-Content -LiteralPath $deployedUi -Value '[{"id":"home.catalog.list","module":"Demo.Catalog"}]' -Encoding UTF8
    $verify=& $verifyEntry -Profile $profileFile -App SampleApp
    if ($verify.VerifiedUi.Count -ne 1 -or $invocations.Count -ne 8) { throw 'Unexpected UI recheck' }
    $invocations.Clear()
    $result=@(& $update @runUi -Apply)
    if (!$result[-1].Applied -or $invocations.Count -ne 7 -or ($invocations -match 'adduimodules')) { throw 'Duplicate UI association' }
    $doc=Get-Content $fixtureUi -Raw | ConvertFrom-Json
    $doc.menu[0].contents[0].display=$false
    $doc | ConvertTo-Json -Depth 7 | Set-Content $fixtureUi -Encoding UTF8
    $invocations.Clear()
    Assert-OpFailure { & $update @runUi -Apply } 'visible menu'
    if ($invocations.Count) { throw 'Ignored hidden Screen' }
    Write-Output 'PASS exact UI scope, ZIP and menu validation, one association before packaging, failure stops, recheck and idempotence'
} finally {
    $env:OP_SOLUTION_PROFILE=$oldProfile
    $env:SITUnifiedVSToolingPlatformBin=$oldBin
    $env:SITUnifiedSystemData=$oldData
    if ($work.FullName -eq [IO.Path]::GetFullPath($dir) -and $work.Name -match '^op-update-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $work.FullName -Force -Recurse
    }
}
