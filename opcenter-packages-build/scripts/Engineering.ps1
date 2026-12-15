#requires -Version 5.1
# Static inspection never evaluates MSBuild tasks. Optional evaluation is only for trusted projects.
function Get-OpCopySetting {
    param([string]$Installer,[string]$Configuration,[string]$Platform,[string]$MSBuildBin)
    $result = [pscustomobject]@{ Installer=$Installer; Configuration=$Configuration; Platform=$Platform
        Stored='Missing'; Evaluated='Unknown'; Method='Static'; Repairable=$false; Reason='' }
    if (!$Installer) { $result.Reason='No Installer'; return $result }
    $doc=[xml]::new()
    $doc.XmlResolver=$null
    $doc.Load($Installer)
    $nodes=$doc.SelectNodes("/*[local-name()='Project']/*[local-name()='PropertyGroup']/*[local-name()='AutoDeployPackage']")
    $possible=$true
    foreach ($node in $nodes) {
        $active=$true
        foreach ($condition in @($node.ParentNode.GetAttribute('Condition'),$node.GetAttribute('Condition'))) {
            if (!$condition) { continue }
            $c=($condition -replace '\s','').Replace('$(Configuration)',$Configuration).Replace('$(Platform)',($Platform -replace '\s',''))
            if ($c -match "^'([^'$]*)'=='([^'$]*)'$") {
                if ($Matches[1] -ne $Matches[2]) { $active=$false }
            } else { $possible=$false }
        }
        if ($active) { $result.Stored=$node.InnerText.Trim() }
    }
    if (!$possible -or $result.Stored -notin 'True','False','Missing') { $result.Stored='Unknown' }
    $result.Repairable=($nodes.Count -le 1 -and $result.Stored -ne 'Unknown' -and
        !$doc.SelectSingleNode("//*[local-name()='AutoDeployPackage']/ancestor-or-self::*[@Condition or local-name()='Choose' or local-name()='Target']") -and
        $doc.SelectNodes("//*[local-name()='AutoDeployPackage']").Count -eq $nodes.Count)
    if (!$doc.SelectSingleNode("//*[local-name()='Import' or local-name()='Choose']") -and $result.Stored -in 'True','False') {
        $result.Evaluated=$result.Stored
    } else { $result.Reason='Imports, conditions or defaults require evaluation. Stored is the project checkbox only.' }
    if ($MSBuildBin) {
        # Use Windows PowerShell in a fresh process with the same VS version as the build.
        $dll=(Get-Item -LiteralPath (Join-Path $MSBuildBin 'Microsoft.Build.dll')).FullName
        $prior=$env:MSBUILD_EXE_PATH
        $pc=$null
        try {
            $env:MSBUILD_EXE_PATH=(Get-Item -LiteralPath (Join-Path $MSBuildBin 'MSBuild.exe')).FullName
            $assembly=[Reflection.Assembly]::LoadFrom($dll)
            if ($assembly.Location -ne $dll) { throw 'Use a new PowerShell process for each MSBuild version.' }
            $props=[Collections.Generic.Dictionary[string,string]]::new()
            $props['Configuration']=$Configuration
            $props['Platform']=$Platform -replace '\s',''
            $pc=[Microsoft.Build.Evaluation.ProjectCollection]::new()
            $versions=@($pc.Toolsets | Where-Object { $_.ToolsPath.TrimEnd('\') -eq [IO.Path]::GetDirectoryName($dll) } |
                ForEach-Object { $_.ToolsVersion })
            if ($versions.Count -ne 1) { throw "Expected one toolset in $MSBuildBin. Check VS Developer PowerShell." }
            $project=$pc.LoadProject($Installer,$props,$versions[0])
            $v=$project.GetPropertyValue('AutoDeployPackage')
            $result.Evaluated=if ($v -in 'true','false') { $v } else { 'Unknown' }
            $result.Method='MSBuild'
            $result.Reason=if ($result.Evaluated -eq 'Unknown') { 'No boolean value after evaluation' } else { '' }
        } finally {
            $env:MSBUILD_EXE_PATH=$prior
            if ($pc) { $pc.UnloadAllProjects(); $pc.Dispose() }
        }
    }
    $result
}

function Test-OpArtifact {
    param([string]$Path,[string]$Name,[string]$Version,[string]$Kind,[string]$RepositoryZip)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead((Get-Item -LiteralPath $Path).FullName)
    try {
        $entries=@($zip.Entries | Where-Object { $_.FullName -eq 'Manifest.xml' })
        if ($entries.Count -ne 1) { throw "Expected one Manifest.xml in $Path" }
        $xml=[xml]::new()
        $xml.XmlResolver=$null
        $stream=$entries[0].Open()
        try { $xml.Load($stream) } finally { $stream.Dispose() }
        $header=$xml.projectmanifest.header
        if (!$Name -or !$Version -or !$Kind -or $header.name -cne $Name -or $header.version -ne $Version -or $header.type -ne $Kind) {
            throw "Wrong manifest in $Path (expected $Kind $Name V$Version)"
        }
    } finally { $zip.Dispose() }
    $hash=(Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
    if ($RepositoryZip -and (Get-FileHash -Algorithm SHA256 -LiteralPath $RepositoryZip -ErrorAction Stop).Hash -ne $hash) {
        throw "Engineering ZIP differs from build: $RepositoryZip"
    }
    $hash
}

function Backup-OpPackage {
    param([string]$Path,[switch]$AllowReplace,[switch]$BackupPackage)
    if (!(Test-Path -LiteralPath $Path)) { return }
    if (!$AllowReplace) { throw "Package exists. Explicit replacement required: $Path" }
    if (!$BackupPackage) { return }
    $backup=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.bak'
    [IO.File]::Copy($Path,$backup,$false)
    if ((Get-FileHash -LiteralPath $Path).Hash -ne (Get-FileHash -LiteralPath $backup).Hash) { throw "Backup mismatch: $backup" }
    $backup
}
