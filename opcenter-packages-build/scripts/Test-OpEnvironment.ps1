#requires -Version 5.1
# Read-only preflight. -App resolves a single application's full Installer identity.
[CmdletBinding()]
param([string]$Profile,[string]$Root,[string]$App,[object[]]$Packages=@(),[string]$ExpectedHash)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'OpSite.ps1')
. (Join-Path $PSScriptRoot 'UiModules.ps1')
$site=Get-OpSite $Profile $Root $ExpectedHash
$c=$site.Config
$bin=$env:SITUnifiedVSToolingPlatformBin
if ($c.machine -ne $env:COMPUTERNAME -or !$bin -or !$env:SITUnifiedSystemData -or
    !(Test-Path -LiteralPath $env:SITUnifiedSystemData -PathType Container)) { throw 'Management machine or OP environment mismatch.' }
if ($c.activeSolution -match '^\s*EXAMPLE') { throw 'Identify the active Solution before applying.' }
foreach ($tool in 'SITUASolutionConf.exe','SITUASolutionAdmin.exe') {
    if (!(Test-Path -LiteralPath (Join-Path $bin $tool) -PathType Leaf)) { throw "Missing $tool in OP bin." }
}
if ($App) {
    if ($Packages.Count) { throw 'Specify App or Packages.' }
    $plan=& (Join-Path $PSScriptRoot 'Update-OpSolution.ps1') -Profile $site.Path -Root $site.Root -App $App
    $Packages=$plan.Packages
}
if (Get-Process -Name SITUASolutionAdmin,SITUASolutionConf -ErrorAction SilentlyContinue) { throw 'Another OP operation is active.' }
$info=Read-OpSolutionInfo $bin
$pattern='(?im)^\s*Solution\s+'+[regex]::Escape($c.activeSolution)+'\s+version\s+([\d.]+)(?=\s|$)'
if ($info -notmatch $pattern) { throw "Cannot confirm active Solution '$($c.activeSolution)' from getsolutioninfo." }
$version=$Matches[1]
$services=@()
foreach ($name in $c.services) {
    $service=Get-Service -Name $name -ErrorAction Stop
    if ($service.Status -ne 'Running') { throw "Service $name is $($service.Status)." }
    $services+=$name
}
$targets=@(Get-OpUiTargets $c $Packages)
foreach ($target in $targets) {
    $doc=Read-OpUiManifest $c $version $target
    if ($doc.modules -ccontains $target.module) { Assert-OpUiMenu $doc $target }
}
$registered=@()
$pending=@()
foreach ($pkg in $Packages) {
    if ($pkg.PackageKind -eq 'Library') { continue }
    if (!$c.engineeringDatabase -or $pkg.PackageKind -ne 'Project') { $pending+=$pkg.PackageName; continue }
    $sql='SELECT COUNT(*) FROM ProjectDefinition p JOIN SolutionDefinition s ON p.SolutionDefinition_Id=s.Id
          WHERE p.IsDeleted=0 AND s.IsDeleted=0 AND p.ProjectName=@app AND p.ProjectVersion=@version AND s.Name=@solution'
    $n=Invoke-OpSiteSql $c.engineeringDatabase $sql @{app=$pkg.PackageName;version=$pkg.PackageVersion;solution=$c.activeSolution}
    if ($n -ne 1) { throw "Cannot confirm unique registration: $($pkg.PackageName) $($pkg.PackageVersion)" }
    $registered+=$pkg.PackageName
}
[pscustomobject]@{Machine=$env:COMPUTERNAME;ActiveSolution=$c.activeSolution;Version=$version;Services=$services
    Registered=$registered;RegistrationPending=$pending;UiTargets=$targets;EnvironmentVerified=$true}
