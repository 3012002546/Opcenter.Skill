#requires -Version 5.1
<#
.SYNOPSIS
Preview missing OP solution dependencies and model BeforeBuild restore settings.
.DESCRIPTION
Use -Apply to write the previewed changes and retain adjacent .bak files.
Does not run MSBuild, restore packages or add assembly references.
.EXAMPLE
.\Repair-OpProjectSetup.ps1 -Solution .\SampleLibrary.sln
.EXAMPLE
.\Repair-OpProjectSetup.ps1 -Solution .\SampleLibrary.sln -Apply
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory,Position=0)][string]$Solution,
    [ValidateSet('Keep','Enable','Disable')][string]$EngineeringCopy='Keep',
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
$audit = Join-Path $PSScriptRoot 'Test-OpProjectSetup.ps1'

function Read-OpSource([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $size = 0
    $encoding = [Text.UTF8Encoding]::new($false,$true)
    if ($bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) {
        $encoding = [Text.UTF8Encoding]::new($true,$true)
        $size = 3
    } elseif (($bytes[0] -eq 255 -and $bytes[1] -eq 254) -or ($bytes[0] -eq 254 -and $bytes[1] -eq 255)) {
        $encoding = [Text.UnicodeEncoding]::new(($bytes[0] -eq 254),$true,$true)
        $size = 2
    }
    $raw = $encoding.GetString($bytes,$size,($bytes.Length-$size))
    if ($raw.Contains([char]0) -or $raw -match '\r(?!\n)' -or
        ($raw.Contains("`r`n") -and $raw -match '(?<!\r)\n')) { throw "Unsupported encoding or mixed line endings: $Path" }
    $nl = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
    [pscustomobject]@{ Path=$Path; Raw=$raw; Updated=$raw; Encoding=$encoding; NL=$nl; Backup=$null }
}

function Add-OpSolutionEdges($File, $Edges) {
    $lines = [Collections.Generic.List[string]]::new()
    $lines.AddRange([string[]]($File.Raw -split '\r?\n'))
    foreach ($group in ($Edges | Group-Object Source)) {
        $start = -1
        $section = -1
        $end = -1
        for ($i=0; $i -lt $lines.Count; $i++) {
            if ($start -lt 0) {
                if ($lines[$i] -match ('^Project\(.*,\s*"' + [regex]::Escape($group.Name) + '"\s*$')) { $start=$i }
            } elseif ($lines[$i] -match '^\s*ProjectSection\(ProjectDependencies\)') {
                if ($section -ge 0) { throw "Duplicate ProjectDependencies for $($group.Name)" }
                $section=$i
            } elseif ($lines[$i] -match '^EndProject\s*$') { $end=$i; break }
        }
        if ($end -lt 0) { throw "Project block not found: $($group.Name)" }
        if ($section -lt 0) {
            $lines.Insert($end,"`tProjectSection(ProjectDependencies) = postProject")
            $lines.Insert($end+1,"`tEndProjectSection")
            $section=$end
        } elseif ($lines[$section] -notmatch '=\s*postProject\s*$' -or
                  !(($lines[($section+1)..$end]) -match '^\s*EndProjectSection\s*$')) {
            throw "Malformed ProjectDependencies for $($group.Name)"
        }
        foreach ($edge in $group.Group) {
            $section++
            $lines.Insert($section,"`t`t$($edge.Target) = $($edge.Target)")
        }
    }
    $File.Updated = $lines -join $File.NL
}

function Add-OpRestoreHook($File, $Setup) {
    # Use XML positions, not a text match: VS templates contain commented targets.
    $raw = $File.Raw
    $nl = $File.NL
    $reader = [Xml.XmlReader]::Create([IO.StringReader]::new($raw))
    $hook = $null
    $close = $null
    try {
        while ($reader.Read()) {
            if ($reader.Depth -eq 0 -and $reader.NodeType -eq 'EndElement' -and $reader.LocalName -eq 'Project') {
                $close = @($reader.LineNumber,($reader.LinePosition-3))
            }
            if ($reader.Depth -eq 1 -and $reader.NodeType -eq 'Element' -and
                $reader.LocalName -eq 'Target' -and $reader.GetAttribute('Name') -eq 'BeforeBuild') {
                $hook = @($reader.LineNumber,($reader.LinePosition-2))
            }
            if ($reader.NodeType -eq 'Element' -and $reader.Depth -le 1 -and $reader.Prefix) {
                throw 'Review prefixed XML namespaces manually.'
            }
        }
    } finally { $reader.Dispose() }
    if (!$close -or (!$Setup.NeedsHook -and !$hook)) { throw 'Cannot locate model XML insertion point.' }
    $pos = if ($hook) { $hook } else { $close }
    $at = 0
    for ($line=1; $line -lt $pos[0]; $line++) { $at = $raw.IndexOf("`n",$at)+1 }
    $padding = $raw.Substring($at,$pos[1])
    $at += $pos[1]
    $pad = if ($hook -and !$padding.Trim()) { $padding } else { '  ' }
    $import = '<Import Project="$(SITUnifiedVSToolingPlatformBin)\Siemens.SimaticIt.ReferenceManager.targets" />'
    $call = '<CallTarget Targets="RestoreSimaticITUAFPackage" />'
    if ($hook) {
        if (!$Setup.NativeRestore) {
            $tag = [regex]::Match($raw.Substring($at), '^<Target\b(?:[^>"'']|"[^"]*"|''[^'']*'')*>')
            if (!$tag.Success) { throw 'Cannot parse BeforeBuild start tag.' }
            $body = "$nl$pad  $call"
            if ($tag.Value.EndsWith('/>')) {
                $replacement = $tag.Value.Substring(0,$tag.Length-2).TrimEnd() + '>' + $body + "$nl$pad</Target>"
                $raw = $raw.Remove($at,$tag.Length).Insert($at,$replacement)
            } else {
                $raw = $raw.Insert($at+$tag.Length,$body)
            }
        }
        if ($Setup.NeedsImport) { $raw = $raw.Insert($at,"$import$nl$pad") }
    } else {
        if ($raw.Substring($at) -notmatch '^</Project\s*>') { throw 'Cannot locate closing Project tag.' }
        $insert = if ($Setup.NeedsImport) { "$pad$import$nl" } else { '' }
        $insert += $pad + '<Target Name="BeforeBuild">' + "$nl$pad  $call$nl$pad</Target>$nl"
        if ($padding.Trim()) { $insert = $nl + $insert }
        $raw = $raw.Insert($at,$insert)
    }
    $check = [xml]::new()
    $check.XmlResolver = $null
    $check.LoadXml($raw)
    $File.Updated = $raw
}

$sln = Read-OpSource (Get-Item -LiteralPath $Solution).FullName
$setup = & $audit -Solution $sln.Path -Detailed
if ($setup.Blockers.Count) { throw ($setup.Blockers -join [Environment]::NewLine) }
$changes = @($setup.Missing | ForEach-Object { "Add dependency: $($_.Description)" })
$files = @()
if ($setup.Missing.Count) {
    Add-OpSolutionEdges $sln $setup.Missing
    $files += $sln
}
if ($setup.NeedsImport -or $setup.NeedsHook -or !$setup.NativeRestore) {
    $root = [IO.Path]::GetDirectoryName($sln.Path) + [IO.Path]::DirectorySeparatorChar
    if (!$setup.Model.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) { throw "Model outside solution directory: $($setup.Model)" }
    $model = Read-OpSource $setup.Model
    Add-OpRestoreHook $model $setup
    $files += $model
    if ($setup.NeedsImport) { $changes += 'Import Siemens.SimaticIt.ReferenceManager.targets' }
    if ($setup.NeedsHook) { $changes += 'Create BeforeBuild' }
    if (!$setup.NativeRestore) { $changes += 'Call RestoreSimaticITUAFPackage in BeforeBuild' }
}

if ($EngineeringCopy -ne 'Keep') {
    $state=$setup.CopyToEngineering
    if (!$state.Repairable) { throw 'Inspect conditional, multiple or absent Installer definitions manually.' }
    $desired=($EngineeringCopy -eq 'Enable').ToString()
    if ($state.Stored -ne $desired) {
        $root=[IO.Path]::GetDirectoryName($sln.Path)+[IO.Path]::DirectorySeparatorChar
        if (!$setup.Installer.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)) { throw 'Installer outside solution.' }
        $iproj=Read-OpSource $setup.Installer
        if ($state.Stored -eq 'Missing') {
            $anchor='</FunctionalBlockName>'
            if ([regex]::Matches($iproj.Raw,$anchor).Count -ne 1) { throw 'Ambiguous installer property group.' }
            $iproj.Updated=$iproj.Raw.Replace($anchor,$anchor+$iproj.NL+"    <AutoDeployPackage>$desired</AutoDeployPackage>")
        } else {
            $pattern='(?i)<AutoDeployPackage>\s*(true|false)\s*</AutoDeployPackage>'
            if ([regex]::Matches($iproj.Raw,$pattern).Count -ne 1) { throw 'Ambiguous AutoDeployPackage markup.' }
            $iproj.Updated=$iproj.Raw -replace $pattern,"<AutoDeployPackage>$desired</AutoDeployPackage>"
        }
        $files+=$iproj
        $changes+="Copy to Engineering Target Folder: $($state.Stored) -> $desired"
    }
}
$status = if ($files.Count) { 'Preview' } else { 'Unchanged' }
$written = @()
if ($Apply -and $files.Count -and $PSCmdlet.ShouldProcess(($files.Path -join ', '),'Repair OP project setup')) {
    $token = [Guid]::NewGuid().ToString('N')
    try {
        foreach ($file in $files) {
            $temp = "$($file.Path).$token.tmp"
            $file.Backup = "$($file.Path).$token.bak"
            try {
                [IO.File]::WriteAllText($temp,$file.Updated,$file.Encoding)
                $current = Read-OpSource $file.Path
                if ($current.Raw -cne $file.Raw -or $current.Encoding.CodePage -ne $file.Encoding.CodePage -or
                    $current.Encoding.GetPreamble().Length -ne $file.Encoding.GetPreamble().Length) {
                    throw "File changed during repair: $($file.Path)"
                }
                [IO.File]::Replace($temp,$file.Path,$file.Backup)
                $written += $file
            } finally {
                if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
            }
        }
        $verified = & $audit -Solution $sln.Path -Detailed
        if ($verified.Issues.Count) { throw ($verified.Issues -join [Environment]::NewLine) }
        if ($EngineeringCopy -ne 'Keep' -and (!$verified.CopyToEngineering.Repairable -or $verified.CopyToEngineering.Stored -ne $desired)) {
            throw 'Copy to Engineering setting did not persist unconditionally.'
        }
        $status = 'Applied'
    } catch {
        $failure = $_
        foreach ($file in $written) {
            try {
                if ((Read-OpSource $file.Path).Raw -cne $file.Updated) { throw 'File changed externally.' }
                [IO.File]::Copy($file.Backup,$file.Path,$true)
            } catch { Write-Warning "Manual recovery required from $($file.Backup): $_" }
        }
        throw $failure
    }
}
[pscustomobject]@{
    Status=$status
    Solution=$sln.Path
    Kind=$setup.Kind
    CopyToEngineering=if ($status -eq 'Applied') { $verified.CopyToEngineering } else { $setup.CopyToEngineering }
    Changes=$changes
    Files=@($files | ForEach-Object { $_.Path })
    Backups=@($written | ForEach-Object { $_.Backup })
}
