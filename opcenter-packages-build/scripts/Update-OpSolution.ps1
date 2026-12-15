#requires -Version 5.1
<#
.SYNOPSIS
Plan or run an ordered build, application reload and current OP Solution deployment.
.DESCRIPTION
Select exactly one of App, Include or Full. There is no default bulk selection.
App is an exact .sln tag. Full is the only way to process the entire profile implicitly.
.PARAMETER App
Single solution file name without extension. No prefix or wildcard expansion.
.PARAMETER Include
An array of exact solution tags. Reload only these apps, then run the shared deployment once.
.EXAMPLE
.\Update-OpSolution.ps1 -App $appName -Apply
.EXAMPLE
.\Update-OpSolution.ps1 -Include $appNames -Apply
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Profile,
    [string]$Root,
    [string]$App,
    [switch]$Full,
    [string[]]$Include=@(),
    [string[]]$Exclude=@(),
    [ValidateSet('2017','2022')][string]$VSVersion='2017',
    [ValidateSet('Debug','Release')][string]$Configuration='Debug',
    [string]$MSBuildPath,
    [switch]$UseEngineering,
    [switch]$AllowReplace,
    [switch]$BackupPackage,
    [switch]$Apply
)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'Engineering.ps1')
$build=Join-Path $PSScriptRoot 'Build-OpSolution.ps1'
. (Join-Path $PSScriptRoot 'OpSite.ps1')
. (Join-Path $PSScriptRoot 'UiModules.ps1')
$site=Get-OpSite $Profile $Root
$c=$site.Config
$Root=$site.Root
if (!$Root -or !(Test-Path -LiteralPath $Root -PathType Container)) { throw 'Set root in the site profile or specify -Root.' }
if ($UseEngineering -and $AllowReplace) { throw 'UseEngineering never replaces packages.' }
if ($BackupPackage -and !$AllowReplace) { throw 'BackupPackage requires separate -AllowReplace authorization.' }
$base=(Get-Item -LiteralPath $Root).FullName.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$byName=$PSBoundParameters.ContainsKey('App')
$byList=$PSBoundParameters.ContainsKey('Include')
if (([int]$byName+[int]$byList+[int]$Full.IsPresent) -ne 1) {
    throw 'Choose exactly one of -App <tag>, -Include <explicit tags> or -Full. No default bulk selection.'
}
if ($byName) {
    if ([string]::IsNullOrWhiteSpace($App) -or $Exclude.Count) { throw 'Specify exactly one App tag without exclusions.' }
    $Include=@($App)
}
if ($byList -and !$Include.Count) { throw 'Empty Include cannot select the full release.' }
$all=@{}
$selected=@()
foreach ($path in $c.solutions) {
    if ($path -isnot [string] -or [IO.Path]::IsPathRooted($path) -or $path -notmatch '\.sln$') {
        throw "Expected a relative solution path: $path"
    }
    $solutionPath=[IO.Path]::GetFullPath([IO.Path]::Combine($base,$path))
    $tag=[IO.Path]::GetFileNameWithoutExtension($path)
    if (!$solutionPath.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -or $all.ContainsKey($tag)) {
        throw "Outside root or duplicate solution: $path"
    }
    $all[$tag]=$solutionPath
    if (($Full -and $tag -notin $Exclude) -or (!$Full -and $tag -in $Include)) {
        $selected+=$solutionPath
    }
}
foreach ($tag in @($Include+$Exclude)) {
    if (!$all.ContainsKey($tag)) { throw "Unknown solution tag: $tag" }
}
if (!$selected.Count) { throw 'No selected solutions.' }
$options=@{Solution=$selected; Target='Rebuild'; Configuration=$Configuration; Platform='Any CPU'
           VSVersion=$VSVersion; PublishToEngineering=(!$UseEngineering); AllowReplace=$AllowReplace.IsPresent; BackupPackage=$BackupPackage.IsPresent}
if ($MSBuildPath) { $options.MSBuildPath=$MSBuildPath }
$packages=@(& $build @options -PlanOnly)
$rank=@{Library=0;Project=1;ExtendedProject=2}
$last=-1
$hashes=@{}
$blocked=@()
foreach ($p in $packages) {
    if ($p.PackageKind -notin $rank.Keys -or $p.PackageName -notmatch '^[\w.-]+$' -or
        $p.PackageVersion -notmatch '^\d+\.\d+\.\d+$' -or !$p.EngineeringZip) {
        throw "Invalid Installer package for $($p.Tag)"
    }
    if ($rank[$p.PackageKind] -lt $last) { throw 'Order required: Library, Project, ExtendedProject.' }
    $last=$rank[$p.PackageKind]
    if ($UseEngineering) {
        $hash=$c.engineeringHashes.($p.Tag)
        if ($hash -notmatch '^[0-9a-f]{64}$' -or $hash -match '^0+$') { throw "Missing verified hash for $($p.Tag)" }
        $hashes[$p.Tag]=$hash
    } else {
        if ($p.RestoreProblems.Count) { $blocked+="[$($p.Tag)] $($p.RestoreProblems -join ' ')" }
        if ($p.WouldReplace -and !$AllowReplace) { $blocked+="[$($p.Tag)] Existing package requires -AllowReplace." }
    }
}
$apps=@($packages | Where-Object { $_.PackageKind -eq 'ExtendedProject' }) +
      @($packages | Where-Object { $_.PackageKind -eq 'Project' })
if (!$apps.Count) { throw 'Select the consuming App or extension. Library cannot be reloaded.' }
$used=@($apps.Tag)
for ($i=$packages.Count-1; $i -ge 0; $i--) {
    $p=$packages[$i]
    if ($p.Tag -notin $used) { throw "Missing consuming App for $($p.Tag). Check packages.reference." }
    $used+=@($p.Upstream)
}

$steps=@()
function New-SolutionStep($tool,$tag,$op,$option) {
    $argv=@('-command',$op)
    if ($option) { $argv+=$option }
    [pscustomobject]@{Sequence=$steps.Count+1;Tag=$tag;Tool=$tool;Operation=$op;Arguments=$argv}
}
$conf='SITUASolutionConf.exe'
$admin='SITUASolutionAdmin.exe'
foreach ($application in $apps) {
    $op=if ($application.PackageKind -eq 'ExtendedProject') { 'reloadextensionapp' } else { 'reloadapp' }
    $steps+=New-SolutionStep $conf $application.Tag $op "-app-name=$($application.PackageName)"
}
$uiTargets=@(Get-OpUiTargets $c $packages)
foreach ($binding in $uiTargets) {
    $argsUI=@("-uiapp-name=$($binding.uiApp)","-uiapp-module=$($binding.module)","-plant-id=$($binding.plant)")
    $association=New-SolutionStep $conf $binding.tag 'adduimodules' $argsUI
    $association | Add-Member NoteProperty IfMissing $binding
    $steps+=$association
}
$steps+=New-SolutionStep $conf 'build' 'buildsolutionpackage' $null
foreach ($op in 'stop','deploy','updatedb','start') {
    $steps+=New-SolutionStep $admin $op $op '-timeout=3600'
}
$mode=if ($UseEngineering) { 'VerifiedEngineering' } else { 'RestoreRebuildAndCopy' }
[pscustomobject]@{Machine=$c.machine;Scope=$c.scope;ActiveSolution=$c.activeSolution;Mode=$mode
    BackupPackage=$BackupPackage.IsPresent; Packages=$packages;UiTargets=$uiTargets;Steps=$steps;Blockers=$blocked;Applied=$false}
if (!$Apply) { return }
if ($blocked.Count) { throw ($blocked -join ' ') }
$bin=$env:SITUnifiedVSToolingPlatformBin
$checks=@{Profile=$site.Path;ExpectedHash=$site.Hash;Packages=$packages}
$target="$($c.machine) / $($c.activeSolution) / $($packages.Tag -join ', ')"
if (!$PSCmdlet.ShouldProcess($target,"$mode then reload, buildsolutionpackage, stop, deploy, updatedb, start")) { return }
$preflight=& (Join-Path $PSScriptRoot 'Test-OpEnvironment.ps1') @checks
if (!$preflight.EnvironmentVerified) { throw 'Environment verification incomplete.' }
if ($preflight.RegistrationPending.Count) { Write-Warning "Confirm registration separately: $($preflight.RegistrationPending -join ', ')" }
if (!$UseEngineering) {
    & $build @options | ForEach-Object {
        if ($_.PSObject.Properties['EngineeringVerified']) {
            $result=$_
            $package=$packages[$hashes.Count]
            if (!$result.EngineeringVerified -or !$result.Success -or $result.ExitCode -ne 0 -or
                $result.RestoreExitCode -ne 0 -or $result.Tag -ne $package.Tag -or
                $result.EngineeringZip -ne $package.EngineeringZip -or $result.SHA256 -notmatch '^[a-f0-9]{64}$') {
                throw "Unverified build or changed target: $($result.Tag). No reload."
            }
            $hashes[$result.Tag]=$result.SHA256
        }
        $_
    }
    if ($hashes.Count -ne $packages.Count) { throw 'Incomplete build results. No reload.' }
}
foreach ($p in $packages) {
    $actual=Test-OpArtifact $p.EngineeringZip $p.PackageName $p.PackageVersion $p.PackageKind
    if ($actual -ne $hashes[$p.Tag]) { throw "Engineering hash mismatch for $($p.Tag). No reload." }
    foreach ($binding in $uiTargets) {
        if ($binding.tag -eq $p.Tag) { Test-OpUiPackage $p $binding }
    }
}
Push-Location -LiteralPath $bin
try {
    foreach ($step in $steps) {
        $startedAt=[DateTimeOffset]::Now
        $watch=[Diagnostics.Stopwatch]::StartNew()
        $code=$null
        $remaining=@($steps | Where-Object { $_.Sequence -gt $step.Sequence } | ForEach-Object { $_.Tag })
        try {
            foreach ($p in $packages) {
                if ((Get-FileHash -LiteralPath $p.EngineeringZip -Algorithm SHA256).Hash -ne $hashes[$p.Tag]) {
                    throw "Package changed after validation: $($p.Tag)"
                }
            }
            if ($step.Operation -eq 'adduimodules') {
                $binding=$step.IfMissing
                $before=Read-OpUiManifest $c $preflight.Version $binding
                if ($before.modules -ccontains $binding.module) {
                    Assert-OpUiMenu $before $binding
                    [pscustomobject]@{Sequence=$step.Sequence;Tag=$step.Tag;Operation=$step.Operation
                        Module=$binding.module;Skipped='AlreadyAssociated';Success=$true;Duration=$watch.Elapsed}
                    continue
                }
            }
            if ($step.Operation -eq 'buildsolutionpackage') {
                foreach ($binding in $uiTargets) {
                    Assert-OpUiMenu (Read-OpUiManifest $c $preflight.Version $binding) $binding
                }
            }
            $exe=Join-Path $bin $step.Tool
            $process=Start-Process -FilePath $exe -WorkingDirectory $bin -ArgumentList $step.Arguments -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
            $code=$process.ExitCode
            $process.Dispose()
            if ($null -eq $code -or $code -ne 0) { throw "ExitCode=$code" }
            if ($step.Operation -eq 'adduimodules') {
                $after=Read-OpUiManifest $c $preflight.Version $binding
                Assert-OpUiMenu $after $binding
                if ($after.modules.Count -ne ($before.modules.Count+1) -or
                    @($before.modules | Where-Object { $after.modules -cnotcontains $_ }).Count) {
                    throw "Unexpected module changes in $($binding.uiApp)."
                }
            }
        } catch {
            [pscustomobject]@{Sequence=$step.Sequence;Tag=$step.Tag;Operation=$step.Operation;ExitCode=$code
                StartedAt=$startedAt.ToString('o');FinishedAt=[DateTimeOffset]::Now.ToString('o')
                Duration=$watch.Elapsed;Success=$false;NotRun=$remaining}
            $hint=if ($step.Operation -eq 'updatedb') {
                ' Deployment completed, start not attempted. Check this run and host for event 30404 (no schema alignment). Never infer this from exit code alone. See references/ui-release.md.'
            } else { '' }
            throw "Failed $($step.Tag) / $($step.Operation): $_. Not run: $($remaining -join ', '). Check current host and database state.$hint"
        }
        [pscustomobject]@{Sequence=$step.Sequence;Tag=$step.Tag;Operation=$step.Operation;ExitCode=$code
            StartedAt=$startedAt.ToString('o');FinishedAt=[DateTimeOffset]::Now.ToString('o')
            Duration=$watch.Elapsed;Success=$true}
    }
} finally { Pop-Location }
try {
    $verification=& (Join-Path $PSScriptRoot 'Test-OpDeployment.ps1') @checks
    if ($verification.ConfiguredChecks -ne 'Passed') { throw 'Incomplete deployment checks.' }
} catch {
    [pscustomobject]@{Applied=$true;Scope=$c.scope;ActiveSolution=$c.activeSolution;RuntimeVerification='Failed';Error="$($_.Exception.Message)"}
    throw "Deployment already applied. Verification failed: $_. Recheck with Test-OpDeployment.ps1 without redeploying."
}
[pscustomobject]@{Applied=$true;Scope=$c.scope;ActiveSolution=$c.activeSolution;Preflight=$preflight
    Verification=$verification;RuntimeVerification=$verification.RuntimeVerification}
