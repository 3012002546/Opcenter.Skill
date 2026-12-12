#requires -Version 5.1
<#
.SYNOPSIS
Restore exact OP packages from a local Engineering\Packages root or flat ZIP folder.
.DESCRIPTION
Reads packages.reference next to the solution. Checks every ZIP manifest before
writing. Restores listed files only, without a dependency solver or Visual Studio.
Existing files with different content require -Overwrite. Back up edits first.
Individual file updates are atomic and can be retried. Success returns normally,
errors terminate the script with nonzero status when run with powershell -File.
.EXAMPLE
.\Restore-OpPackages.ps1 -Solution 'C:\Example\OP\ExtensionProjects\SampleExtension\SampleExtension.sln' -CheckOnly
.EXAMPLE
.\Restore-OpPackages.ps1 -Solution 'C:\Example\OP\ExtensionProjects\SampleExtension\SampleExtension.sln' -Repository 'C:\Example\OfflinePackages'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)]
    [string]$Solution,
    [string]$Repository,
    [switch]$CheckOnly,
    [switch]$EngineeringLayout,
    [switch]$Overwrite
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Read-OpXml([IO.Stream]$Stream) {
    try {
        $document = [xml]::new()
        $document.XmlResolver = $null
        $document.Load($Stream)
        return $document
    } finally {
        $Stream.Dispose()
    }
}

function Assert-OpPath([string]$Path) {
    if (([IO.Directory]::Exists($Path) -or [IO.File]::Exists($Path)) -and
        ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to write through a link: $Path"
    }
}

function Restore-OpFile($Entry, [string]$Path) {
    $exists = [IO.File]::Exists($Path)
    if ($exists) {
        $stream = $Entry.Open()
        try {
            $expected = (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash
        } finally {
            $stream.Dispose()
        }
        if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $expected) {
            return 0
        }
        if (!$Overwrite) {
            throw "Local file differs from ZIP: $Path. Back up changes and use -Overwrite to replace it."
        }
    }
    $parent = [IO.Path]::GetDirectoryName($Path)
    [void][IO.Directory]::CreateDirectory($parent)
    $tempFile = [IO.Path]::Combine($parent, [IO.Path]::GetRandomFileName())
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, $tempFile)
        if ($exists) {
            [IO.File]::Replace($tempFile, $Path, [NullString]::Value)
        } else {
            [IO.File]::Move($tempFile, $Path)
        }
    } finally {
        if ([IO.File]::Exists($tempFile)) { [IO.File]::Delete($tempFile) }
    }
    return 1
}

$inputItem = Get-Item -LiteralPath $Solution
if ($inputItem.PSIsContainer) {
    $root = $inputItem.FullName
} elseif ($inputItem.Extension -eq '.sln' -or $inputItem.Name -eq 'packages.reference') {
    $root = $inputItem.DirectoryName
} else {
    throw 'Expected a solution directory, a .sln file or packages.reference.'
}
$referenceFile = Join-Path $root 'packages.reference'
$document = Read-OpXml ([IO.File]::OpenRead($referenceFile))
if ($document.DocumentElement.Name -notin 'referenceManager','functionalblocks' -or
    $document.DocumentElement.NamespaceURI) {
    throw "Unsupported reference format: $referenceFile"
}
$nodes = $document.SelectNodes('/referenceManager/functionalblocks/functionalblock | /referenceManager/projects/project | /functionalblocks/functionalblock')
if (!$nodes.Count) {
    Write-Output 'No packages listed.'
    return
}
if (!$Repository) {
    $dataRoot = $env:SITUnifiedSystemData
    if (!$dataRoot) { $dataRoot = Join-Path $env:ProgramData 'Siemens\SimaticIT\Unified' }
    $Repository = Join-Path $dataRoot 'Engineering\Packages'
}
$repo = (Get-Item -LiteralPath $Repository).FullName
$cache = Join-Path $root 'SimaticITPackages'
$packages = @{}
$issues = [Collections.Generic.List[string]]::new()
foreach ($node in $nodes) {
    $name = $node['name'].InnerText
    $version = $node['version'].InnerText
    $type = $node['type'].InnerText
    if (!$name -or $name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $version -notmatch '^\d{1,2}\.\d{1,2}(\.\d{1,2})?$' -or $type -notin 'Library','Project') {
        throw "Invalid package entry in $referenceFile : $($node.OuterXml)"
    }
    $version = ($version.Split('.') | ForEach-Object { ([int]$_).ToString('00') }) -join '.'
    $zipName = $name + 'V' + $version + '.zip'
    $folder = if ($type -eq 'Library') { 'FunctionalBlocks' } else { 'Projects' }
    $zip = [IO.Path]::Combine($repo, $folder, $zipName)
    if (!$EngineeringLayout -and ![IO.File]::Exists($zip)) { $zip = [IO.Path]::Combine($repo, $zipName) }
    if (![IO.File]::Exists($zip)) {
        $issues.Add("Missing $folder\$zipName")
        continue
    }
    $target = if ($type -eq 'Library') { $cache } else { Join-Path $cache 'Apps' }
    $destination = [IO.Path]::Combine($target, $name + '_' + $version)
    $packages[$destination] = $zip
    try {
        $archive = [IO.Compression.ZipFile]::OpenRead($zip)
        try {
            $manifest = $archive.GetEntry('Manifest.xml')
            if (!$manifest) { throw 'Missing Manifest.xml' }
            $header = (Read-OpXml ($manifest.Open())).SelectSingleNode('/projectmanifest/header')
            if ($header.name -ne $name -or $header.version -ne $version -or $header.type -ne $type) {
                throw 'Manifest name, version or type does not match packages.reference'
            }
        } finally {
            $archive.Dispose()
        }
    } catch {
        $issues.Add("$zipName - $($_.Exception.Message)")
    }
}
if ($issues.Count) {
    throw (("Package check failed in $repo" + [Environment]::NewLine) + ($issues -join [Environment]::NewLine))
}
Write-Output "Verified $($packages.Count) package manifests for $root"
if ($CheckOnly) { return }

Assert-OpPath $cache
Assert-OpPath (Join-Path $cache 'Apps')
$written = 0
foreach ($destination in ($packages.Keys | Sort-Object)) {
    Assert-OpPath $destination
    $archive = [IO.Compression.ZipFile]::OpenRead($packages[$destination])
    try {
        foreach ($entry in $archive.Entries) {
            $relative = $entry.FullName.Replace('\','/')
            if (!$entry.Name -or $relative.StartsWith('model/signals/')) { continue }
            $path = $destination
            foreach ($part in $relative.Split('/')) {
                if (!$part -or $part -match '[. ]$' -or
                    $part.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
                    throw "Invalid ZIP entry: $relative"
                }
                $path = [IO.Path]::Combine($path, $part)
                Assert-OpPath $path
            }
            $written += Restore-OpFile $entry $path
        }
    } finally {
        $archive.Dispose()
    }
}
Write-Output "Restored $($packages.Count) packages in $cache. Files written: $written"
