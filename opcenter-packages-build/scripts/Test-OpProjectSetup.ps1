#requires -Version 5.1
<#
.SYNOPSIS
Inspect one OP solution without VS. Merge solution dependencies and ProjectReference
edges, then compare the recognized Library, App or EApp roles with the template.
The returned object also describes the model's direct BeforeBuild configuration.
#>
[CmdletBinding()]
param([Parameter(Mandatory, Position=0)][string]$Solution, [switch]$Detailed,
      [string]$Configuration='Debug',[string]$Platform='Any CPU',[string]$MSBuildBin)
. (Join-Path $PSScriptRoot 'Engineering.ps1')

$ErrorActionPreference = 'Stop'
$sln = Get-Item -LiteralPath $Solution
if ($sln.PSIsContainer -or $sln.Extension -ne '.sln') { throw 'Specify an OP .sln file.' }
$installer = $null
$projects = @{}
$paths = @{}
$roles = @{}
$missing = [Collections.Generic.List[object]]::new()
$blocked = [Collections.Generic.List[string]]::new()
$current = $null
$inDependencies = $false
foreach ($line in (Get-Content -LiteralPath $sln.FullName -Encoding UTF8)) {
    if ($line -match '^Project\("[^"]+"\)\s*=\s*"([^"]+)",\s*"([^"]+\.(?:umproj|pmproj|csproj|iproj))",\s*"(\{[^}]+\})"') {
        $name, $relative, $id = $Matches[1], $Matches[2], $Matches[3]
        $path = [IO.Path]::GetFullPath((Join-Path $sln.DirectoryName $relative))
        $role = switch ([IO.Path]::GetExtension($path)) {
            '.umproj' { 'Model' }
            '.pmproj' { 'Model' }
            '.iproj'  { 'Installer' }
            default   { $name.Split('.')[-1] }
        }
        if ($roles.ContainsKey($role)) { throw "Ambiguous project role '$role' in $Solution. Inspect manually." }
        if ($projects.ContainsKey($id) -or $paths.ContainsKey($path)) { throw "Duplicate project: $name" }
        $current = [pscustomobject]@{ Name=$name; Path=$path; Id=$id; Role=$role; Dependencies=@{} }
        $projects[$id] = $current
        $roles[$role] = $id
        $paths[$path] = $id
    } elseif ($line -match '^\s*ProjectSection\(ProjectDependencies\)') {
        $inDependencies = $true
    } elseif ($line -match '^\s*EndProjectSection') {
        $inDependencies = $false
    } elseif ($line -match '^EndProject\s*$') {
        $current = $null
    } elseif ($current -and $inDependencies -and $line -match '^\s*(\{[^}]+\})\s*=\s*\1\s*$') {
        $current.Dependencies[$Matches[1]] = 'sln'
    } elseif ($current -and $inDependencies -and $line.Trim()) {
        $blocked.Add("Invalid ProjectDependencies entry in $($current.Name): $line")
    }
}
if (!$roles.ContainsKey('Model')) { throw "No .umproj or .pmproj in $Solution" }
$issues = [Collections.Generic.List[string]]::new()
$edges = [Collections.Generic.List[string]]::new()
foreach ($project in $projects.Values) {
    $xml = [xml]::new()
    $xml.XmlResolver = $null
    $xml.Load($project.Path)
    $guid = $xml.SelectSingleNode("//*[local-name()='ProjectGuid']").InnerText
    if ($guid -and $guid.Trim('{}') -ne $project.Id.Trim('{}')) { $blocked.Add("ProjectGuid mismatch in $($project.Name)") }
    if ($project.Role -eq 'Model') { $model = $xml }
    if ($project.Role -eq 'Installer') { $installer = $project.Path }
    foreach ($ref in $xml.SelectNodes("//*[local-name()='ProjectReference']")) {
        if (!$ref.Include -or $ref.Include -match '[$@%]\(|[;*?]' -or $ref.SelectSingleNode('ancestor-or-self::*[@Condition]')) {
            $blocked.Add("Review dynamic or conditional ProjectReference in $($project.Name): $($ref.Include)")
            continue
        }
        $target = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetDirectoryName($project.Path)) $ref.Include))
        if (!$paths.ContainsKey($target)) {
            if (![IO.File]::Exists($target)) { $blocked.Add("Missing ProjectReference: $target") }
            continue
        }
        $id = $paths[$target]
        if ($ref.Project -and $ref.Project.Trim('{}') -ne $id.Trim('{}')) {
            $blocked.Add("ProjectReference GUID mismatch: $($project.Name) -> $($ref.Include)")
            continue
        }
        $project.Dependencies[$id] = 'ProjectReference'
    }
    foreach ($id in $project.Dependencies.Keys) {
        if (!$projects.ContainsKey($id)) { $blocked.Add("Unknown dependency in $($project.Name): $id"); continue }
        $edges.Add("$($project.Role) -> $($projects[$id].Role) [$($project.Dependencies[$id])]")
    }
}

$kind = $model.SelectSingleNode("//*[local-name()='FunctionalBlockType']").InnerText
if (!$kind -and $roles.Model -and $projects[$roles.Model].Path.EndsWith('.umproj')) { $kind = 'Library' }
if (!$kind -and $projects[$roles.Model].Path -match '\.pmproj$') { $kind = 'Project' }
if ($kind -in 'Library','Project','ExtendedProject','App','EApp') {
    $expected = @{
        RemoteArtifacts = @('Model')
        CommandHandler = @('Model','RemoteArtifacts')
        EventHandler = @('Model','CommandHandler','RemoteArtifacts')
        Installer = @('Model','CommandHandler','EventHandler','RemoteArtifacts')
    }
    if ($kind -ne 'Library') {
        $expected.EventHandler = @('Model','RemoteArtifacts')
        $expected.ReadingFunctionHandler = @('Model','RemoteArtifacts')
        $expected.Installer += 'ReadingFunctionHandler','UserInterface'
    }
    foreach ($role in ($expected.Keys | Sort-Object)) {
        if (!$roles.ContainsKey($role)) { continue }
        $source = $projects[$roles[$role]]
        foreach ($need in $expected[$role]) {
            if ($roles.ContainsKey($need) -and !$source.Dependencies.ContainsKey($roles[$need])) {
                $issues.Add("Missing dependency: $role -> $need")
                $missing.Add([pscustomobject]@{ Source=$source.Id; Target=$roles[$need]; Description="$role -> $need" })
            }
        }
    }
    foreach ($id in $projects[$roles.Model].Dependencies.Keys) {
        if ($projects.ContainsKey($id)) { $blocked.Add("Unexpected dependency: Model -> $($projects[$id].Role)") }
    }
} else {
    $blocked.Add("Unknown FunctionalBlockType: $kind")
}

# XML selection ignores the commented BeforeBuild example left by the VS template.
$restoreStart = $blocked.Count
$imports = @($model.Project.Import | Where-Object { $_.Project -match '(^|[\\/])Siemens\.SimaticIt\.ReferenceManager\.targets$' })
$hooks = @($model.Project.Target | Where-Object { $_.Name -eq 'BeforeBuild' })
$calls = @($hooks | ForEach-Object { $_.CallTarget } | Where-Object {
    $_.Targets -match '(?:^|;)\s*RestoreSimaticITUAFPackage\s*(?:;|$)'
})
$otherCalls = @($model.SelectNodes("//*[local-name()='CallTarget']") | Where-Object {
    $_ -notin $calls -and $_.Targets -match '(?:^|;)\s*RestoreSimaticITUAFPackage\s*(?:;|$)'
})
if ($otherCalls.Count) { $blocked.Add('Check additional restore calls outside BeforeBuild.') }
if ($imports.Count -gt 1 -or $hooks.Count -gt 1 -or $calls.Count -gt 1) { $blocked.Add('Duplicate import, BeforeBuild or restore call.') }
foreach ($call in $calls) {
    if (@($call.Targets -split ';' | Where-Object { $_.Trim() -eq 'RestoreSimaticITUAFPackage' }).Count -gt 1) {
        $blocked.Add('Repeated restore in CallTarget.')
    }
}
foreach ($node in $model.SelectNodes("//*[local-name()='Import' or local-name()='Target']")) {
    if ($node.ParentNode -eq $model.DocumentElement) { continue }
    if ($node.Name -eq 'BeforeBuild' -or $node.Project -match 'Siemens\.SimaticIt\.ReferenceManager\.targets$') {
        $blocked.Add('Review nested ReferenceManager import or BeforeBuild.')
    }
}
if ($imports.Count -ne 1) { $issues.Add("ReferenceManager imports: $($imports.Count), expected 1") }
if ($hooks.Count -eq 1 -and $hooks[0].SelectSingleNode("following-sibling::*[local-name()='Import']")) {
    $blocked.Add('An import follows BeforeBuild. Check for a later target override.')
}
foreach ($node in @($imports) + @($hooks) + @($calls)) {
    if ($node.Condition) { $blocked.Add("Conditional $($node.LocalName): $($node.Condition)") }
}
if ($hooks.Count -ne 1 -or $calls.Count -ne 1) {
    $issues.Add("BeforeBuild targets: $($hooks.Count), RestoreSimaticITUAFPackage calls: $($calls.Count), expected 1 each")
}
$restoreProblems = $blocked.GetRange($restoreStart,($blocked.Count-$restoreStart)).ToArray()
if ($calls.Count -and !$imports.Count) { $restoreProblems += 'Restore target import is missing.' }
if ($Detailed) {
    # Test for cycles in the proposed graph, including ProjectReference edges.
    $pending = @{}
    foreach ($project in $projects.Values) { $pending[$project.Id] = @($project.Dependencies.Keys) }
    foreach ($item in $missing) { $pending[$item.Source] += $item.Target }
    while ($pending.Count) {
        $ready = @($pending.Keys | Where-Object { !($pending[$_] | Where-Object { $pending.ContainsKey($_) }) })
        if (!$ready.Count) {
            $blocked.Add("Dependency cycle involving: $(($pending.Keys | ForEach-Object { $projects[$_].Name }) -join ', ')")
            break
        }
        foreach ($id in $ready) { $pending.Remove($id) }
    }
}
$result = [pscustomobject]@{
    Solution = $sln.FullName
    Kind = $kind
    Model = $projects[$roles.Model].Path
    ModelId = $roles.Model
    RestoreProblems = $restoreProblems
    Installer = $installer
    CopyToEngineering = Get-OpCopySetting $installer $Configuration $Platform $MSBuildBin
    Dependencies = @($edges | Sort-Object)
    NativeRestore = ($calls.Count -gt 0)
    OtherRestoreCall = ($otherCalls.Count -gt 0)
    Issues = @(@($issues.ToArray() + $blocked.ToArray()) | Sort-Object)
}
if ($Detailed) {
    $result | Add-Member NoteProperty Missing $missing.ToArray()
    $result | Add-Member NoteProperty Blockers $blocked.ToArray()
    $result | Add-Member NoteProperty NeedsImport ($imports.Count -eq 0)
    $result | Add-Member NoteProperty NeedsHook ($hooks.Count -eq 0)
}
$result
