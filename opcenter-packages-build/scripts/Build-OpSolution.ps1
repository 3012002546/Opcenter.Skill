#requires -Version 5.1
<#
.SYNOPSIS
Run ordered OP solutions, one MSBuild at a time. Use -PlanOnly for a static walkthrough.
.DESCRIPTION
Tags are solution base names. Include takes precedence over Exclude.
CheckOnly also inspects the local toolchain and current Engineering repository.
Run the Siemens RestorePackages task separately before building each solution.
Keep the model's BeforeBuild hook independent. Never install new packages.
Publishing to Engineering is opt-in. No server update commands are invoked.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)][string[]]$Solution,
    [ValidateSet('Debug','Release')][string]$Configuration = 'Debug',
    [string]$Platform = 'Any CPU',
    [string]$MSBuildPath,
    [switch]$CheckOnly,
    [switch]$PlanOnly,
    [ValidateSet('2017','2022')][string]$VSVersion = '2017',
    [ValidateSet('Build','Rebuild')][string]$Target = 'Rebuild',
    [string[]]$Include = @(),
    [string[]]$Exclude = @(),
    [switch]$PublishToEngineering
)
$ErrorActionPreference = 'Stop'
$config = "$Configuration|$Platform"
$publish = $PublishToEngineering.IsPresent.ToString().ToLowerInvariant()
$options = @("/t:$Target", "/p:Configuration=$Configuration", "/p:Platform=$Platform", '/m',
             "/p:AutoDeployPackage=$publish", '/p:RunDebugRegistry=false', '/nr:false', '/nologo')
$restoreFile = 'Siemens.SimaticIt.ReferenceManager.targets'
$tasks = @()
$producers = @{}
foreach ($file in $Solution) {
    $tag = [IO.Path]::GetFileNameWithoutExtension($file)
    if ($Include.Count) {
        if ($tag -notin $Include) { continue }
    } elseif ($tag -in $Exclude) { continue }
    if ($tag -in @($tasks | ForEach-Object { $_.Tag })) { throw "Duplicate solution tag: $tag" }
    $sln = Get-Item -LiteralPath $file
    $lines = Get-Content -LiteralPath $sln.FullName -Encoding UTF8
    if ($lines.Trim() -notcontains "$config = $config") { throw "Configuration $config missing in $file" }
    $setup = & (Join-Path $PSScriptRoot 'Test-OpProjectSetup.ps1') -Solution $sln.FullName
    foreach ($issue in $setup.Issues) { Write-Warning "[$tag] $issue" }
    $restoreMode = 'Standalone'
    $restoreOptions = @('/t:RestoreSimaticITUAFPackage',
        "/p:ReferenceManagerSolutionDirectory=$($sln.DirectoryName)",
        '/p:ReferenceManagerPackageInfoFileName=packages.reference', '/nr:false', '/nologo')
    $problems = @($setup.RestoreProblems)
    $buildEntry = [regex]::Escape("$($setup.ModelId).$config.Build.0")
    if ($setup.NativeRestore -and !($lines -match "^\s*$buildEntry\s*=")) {
        $problems += "Model is not selected for $config. Check Solution Configuration Manager."
    }
    if ($problems.Count) { $restoreMode = 'Review' }
    $task = [pscustomobject]@{
        Tag=$tag; Path=$sln.FullName; Setup=$setup; Index=$tasks.Count; Sources=@()
        RestoreMode=$restoreMode; RestoreOptions=$restoreOptions; Problems=$problems
        Output=$null; Version=$null; Started=$null; External=@()
    }
    if ($setup.Installer) {
        $xml = [xml]::new()
        $xml.XmlResolver = $null
        $xml.Load($setup.Installer)
        $props = $xml.Project.PropertyGroup
        $prefix = $xml.SelectSingleNode("//*[local-name()='FunctionalBlockPrefix']").InnerText
        $block = $xml.SelectSingleNode("//*[local-name()='FunctionalBlockName']").InnerText
        $task.Version = $xml.SelectSingleNode("//*[local-name()='FunctionalBlockVersion']").InnerText
        $name = "$prefix.$block"
        if ($prefix -and $block -and $task.Version) {
            if ($producers.ContainsKey($name)) { throw "Multiple producers for $name" }
            $producers[$name] = $task
            $dirs = @($props | Where-Object {
                $_.OutputPath -and ($_.Condition -replace '\s','') -like "*'$($config -replace '\s','')'"
            } | ForEach-Object { $_.OutputPath })
            if ($dirs.Count -eq 1 -and !$dirs[0].Contains('$(')) {
                $task.Output = [IO.Path]::Combine([IO.Path]::GetDirectoryName($setup.Installer),
                    $dirs[0], $name + 'V' + $task.Version + '.zip')
            }
        }
    }
    $tasks += $task
}
if (!$tasks.Count) { throw 'No selected solutions.' }
foreach ($tag in $Include) {
    if ($tag -notin $tasks.Tag) { throw "Unknown Include tag: $tag" }
}

# Match the selected producers to consumers by manifest name, never by short tag.
$dataRoot = $env:SITUnifiedSystemData
if (!$dataRoot) { $dataRoot = Join-Path $env:ProgramData 'Siemens\SimaticIT\Unified' }
foreach ($task in $tasks) {
    $manifest = Join-Path ([IO.Path]::GetDirectoryName($task.Path)) 'packages.reference'
    if (![IO.File]::Exists($manifest)) {
        $task.Problems += "Missing $manifest"
        $task.RestoreMode = 'Review'
        continue
    }
    $xml = [xml]::new()
    $xml.XmlResolver = $null
    $xml.Load($manifest)
    foreach ($ref in $xml.SelectNodes('/referenceManager/functionalblocks/functionalblock | /referenceManager/projects/project | /functionalblocks/functionalblock')) {
        $name = $ref['name'].InnerText
        if (!$name) { throw "Missing reference name in $manifest" }
        if (!$producers.ContainsKey($name)) {
            $task.External += "$name V$($ref['version'].InnerText)"
            continue
        }
        $source = $producers[$name]
        if ($source.Index -ge $task.Index) { throw "Order required: $($source.Tag) before $($task.Tag)" }
        if ([version]$ref['version'].InnerText -ne [version]$source.Version) {
            throw "Version mismatch: $name $($source.Version) vs $($task.Tag) $($ref['version'].InnerText)"
        }
        $folder = if ($ref['type'].InnerText -eq 'Library') { 'FunctionalBlocks' } else { 'Projects' }
        $repoZip = [IO.Path]::Combine($dataRoot, 'Engineering\Packages', $folder, $name + 'V' + $source.Version + '.zip')
        $task.Sources += [pscustomobject]@{ Producer=$source; RepoZip=$repoZip }
        if (!$PublishToEngineering) { Write-Warning "[$($task.Tag)] Publishing disabled. Engineering must already match $($source.Tag)." }
    }
}
if ($PlanOnly) {
    foreach ($task in $tasks) {
        [pscustomobject]@{
            Step=$task.Index+1; Tag=$task.Tag; VS=$VSVersion; Kind=$task.Setup.Kind
            Upstream=@($task.Sources | ForEach-Object { $_.Producer.Tag })
            ExternalPackages=$task.External
            RestoreMode=$task.RestoreMode; RestoreProblems=$task.Problems
            RestoreProject=$restoreFile; RestoreArguments=$task.RestoreOptions
            BeforeBuildRefresh=$task.Setup.NativeRestore
            NativeRestore=$task.Setup.NativeRestore; Issues=$task.Setup.Issues
            Solution=$task.Path; Arguments=$options; ExpectedZip=$task.Output
        }
    }
    return
}

foreach ($task in $tasks) {
    if ($task.Problems.Count) { throw "[$($task.Tag)] $($task.Problems -join ' ')" }
}
$major = if ($VSVersion -eq '2017') { 15 } else { 17 }
if (!$MSBuildPath) { $MSBuildPath = $env:msbuild }
if (!$MSBuildPath) {
    $locator = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (!(Test-Path -LiteralPath $locator)) { throw 'Set -MSBuildPath to the OP workstation MSBuild.exe.' }
    $range = if ($major -eq 15) { '[15.9,16.0)' } else { '[17.0,18.0)' }
    $vs = & $locator -latest -products '*' -version $range -requires Microsoft.Component.MSBuild -property installationPath
    if (!$vs) { throw "VS $VSVersion with MSBuild was not found." }
    $sub = if ($major -eq 15) { '15.0' } else { 'Current' }
    $MSBuildPath = Join-Path $vs "MSBuild\$sub\Bin\MSBuild.exe"
}
if (Test-Path -LiteralPath $MSBuildPath -PathType Container) { $MSBuildPath = Join-Path $MSBuildPath 'MSBuild.exe' }
$engine = Get-Item -LiteralPath $MSBuildPath
if ($engine.Name -ne 'MSBuild.exe' -or $engine.VersionInfo.FileMajorPart -ne $major) {
    throw "Use VS $VSVersion MSBuild $major for this build: $MSBuildPath"
}
$bin = $env:SITUnifiedVSToolingPlatformBin
if (!$bin) { throw 'Missing SITUnifiedVSToolingPlatformBin. Check Project Studio installation.' }
foreach ($file in 'Siemens.SimaticIt.DSL.targets','Siemens.SimaticIt.Build.Installer.targets',
                  $restoreFile,'SimaticIT.Engineering.VSPackage.Builds.Tasks.dll') {
    if (!(Test-Path -LiteralPath (Join-Path $bin $file) -PathType Leaf)) { throw "Missing $file in $bin" }
}
$restoreProject = Join-Path $bin $restoreFile
foreach ($task in $tasks) {
    # Source validation is read-only. Run it after any upstream package has been built.
    & (Join-Path $PSScriptRoot 'Restore-OpPackages.ps1') -Solution $task.Path -CheckOnly -EngineeringLayout
    Write-Output "Preflight passed: $($task.Tag) [$config] via $($engine.FullName)"
    if ($CheckOnly) { continue }
    foreach ($item in $task.Sources) {
        $source = $item.Producer
        if (!$source.Output) { throw "Cannot infer OutputPath for $($source.Tag). Check the installer output manually." }
        $zip = Get-Item -LiteralPath $source.Output
        if ($Target -eq 'Rebuild' -and $zip.LastWriteTimeUtc -lt $source.Started) {
            throw "Upstream ZIP predates Rebuild: $zip"
        }
        if ((Get-FileHash -LiteralPath $zip.FullName).Hash -ne (Get-FileHash -LiteralPath $item.RepoZip).Hash) {
            throw "Upstream ZIP differs from Engineering: $($item.RepoZip)"
        }
    }
    # The standalone Siemens target needs only the solution directory and manifest.
    # Finish this MSBuild process before loading the .sln in a separate invocation.
    Write-Output "[$($task.Tag)] Restore Packages (standalone)"
    $restoreOptions = $task.RestoreOptions
    & $engine.FullName $restoreProject @restoreOptions
    $restoreCode = $LASTEXITCODE
    if ($restoreCode -ne 0) {
        throw "Restore Packages failed for $($task.Tag) with exit code $restoreCode. Solution build skipped."
    }
    Write-Output "[$($task.Tag)] Restore Packages succeeded. Starting $Target (BeforeBuild refresh configured: $($task.Setup.NativeRestore))."
    $task.Started = [DateTime]::UtcNow
    & $engine.FullName $task.Path @options
    $code = $LASTEXITCODE
    [pscustomobject]@{ Tag=$task.Tag; RestoreExitCode=$restoreCode; Success=($code -eq 0); ExitCode=$code; Duration=([DateTime]::UtcNow - $task.Started) }
    if ($code -ne 0) { throw "MSBuild failed for $($task.Tag) with exit code $code." }
}
