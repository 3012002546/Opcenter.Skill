#requires -Version 5.1
# Standalone, explicit scope only. No deployment script invokes this entry point.
[CmdletBinding(SupportsShouldProcess)]
param([string]$Profile,[string]$Root,[switch]$Solution,[string[]]$Database=@(),[string[]]$PackageTag=@(),[switch]$Apply)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'OpSite.ps1')
. (Join-Path $PSScriptRoot 'Engineering.ps1')
if (!$Solution -and !$Database.Count -and !$PackageTag.Count) { throw 'Select explicit backup scope: -Solution, -Database or -PackageTag.' }
$site=Get-OpSite $Profile $Root
$c=$site.Config
$seen=@{}
foreach ($db in $Database) {
    if ($db -notmatch '^[\w-][\w.-]{0,127}$' -or $seen.ContainsKey($db) -or $db -in 'master','model','msdb','tempdb') {
        throw "Invalid or duplicate application database: $db"
    }
    $seen[$db]=$true
}
$pkgs=@()
$seen=@{}
foreach ($tag in $PackageTag) {
    if (!$site.Root -or !$tag -or $seen.ContainsKey($tag)) { throw 'Expected code root and unique package tags.' }
    $seen[$tag]=$true
    $base=(Get-Item -LiteralPath $site.Root).FullName.TrimEnd('\')+'\'
    $rel=@($c.solutions | Where-Object { [IO.Path]::GetFileNameWithoutExtension($_) -eq $tag })
    if ($rel.Count -ne 1 -or [IO.Path]::IsPathRooted($rel[0]) -or $rel[0] -notmatch '\.sln$') { throw "Invalid package tag: $tag" }
    $path=[IO.Path]::GetFullPath([IO.Path]::Combine($base,$rel[0]))
    if (!$path.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)) { throw 'Solution outside root.' }
    $pkg=& (Join-Path $PSScriptRoot 'Build-OpSolution.ps1') -Solution $path -PlanOnly
    $hash=Test-OpArtifact $pkg.EngineeringZip $pkg.PackageName $pkg.PackageVersion $pkg.PackageKind
    $pkgs+=[pscustomobject]@{Path=$pkg.EngineeringZip;Hash=$hash}
}
[pscustomobject]@{Machine=$c.machine;ActiveSolution=$c.activeSolution;SolutionBackup=$Solution.IsPresent
    Databases=$Database;Packages=$pkgs;Applied=$false}
if (!$Apply -or !$PSCmdlet.ShouldProcess("$($c.machine) / $($c.activeSolution)",'Create selected backups only')) { return }
$check=& (Join-Path $PSScriptRoot 'Test-OpEnvironment.ps1') -Profile $site.Path -ExpectedHash $site.Hash
if (!$check.EnvironmentVerified) { throw 'Unverified backup target.' }
$id='op-'+[guid]::NewGuid().ToString('N')
if ($Database.Count) {
    $dir=Invoke-OpSiteSql master "SELECT CONVERT(nvarchar(4000),SERVERPROPERTY('InstanceDefaultBackupPath'))"
    if (!$dir -or $dir -notmatch '^[A-Za-z]:\\' -or !(Test-Path -LiteralPath $dir -PathType Container)) { throw 'Expected local SQL default backup directory.' }
    foreach ($db in $Database) {
        $ok=Invoke-OpSiteSql master "SELECT COUNT(*) FROM sys.databases WHERE database_id>4 AND name=@db AND state=0" @{db=$db}
        if ($ok -ne 1) { throw "Database unavailable: $db" }
    }
}
foreach ($item in $pkgs) {
    $file=$item.Path+'.'+$id+'.bak'
    [IO.File]::Copy($item.Path,$file,$false)
    if ((Get-FileHash -LiteralPath $file).Hash -ne $item.Hash) { throw "Backup mismatch: $file" }
    [pscustomobject]@{Kind='Package';Path=$file;SHA256=$item.Hash;Verified=$true}
}
if ($Solution) {
    $file=Join-Path $env:SITUnifiedSystemData "Engineering\Packages\Solutions\$id.zip"
    if (Test-Path -LiteralPath $file) { throw "Existing backup: $file" }
    $bin=$env:SITUnifiedVSToolingPlatformBin
    Push-Location -LiteralPath $bin
    try {
        $output=& (Join-Path $bin 'SITUASolutionConf.exe') -command backupsolution "-package-name=$id" "-description=Manual-$id"
        if ($LASTEXITCODE -ne 0) { throw "backupsolution failed: $LASTEXITCODE $output" }
    } finally { Pop-Location }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive=[IO.Compression.ZipFile]::OpenRead($file)
    try {
        if (!$archive.Entries.Count) { throw 'Empty solution backup.' }
        foreach ($entry in $archive.Entries) {
            $stream=$entry.Open()
            try { $stream.CopyTo([IO.Stream]::Null) } finally { $stream.Dispose() }
        }
    } finally { $archive.Dispose() }
    [pscustomobject]@{Kind='Solution';Path=$file;SHA256=(Get-FileHash -LiteralPath $file).Hash;Verified=$true}
}
foreach ($db in $Database) {
    $file=Join-Path $dir "$id-$db.bak"
    if (Test-Path -LiteralPath $file) { throw "Existing backup: $file" }
    $null=Invoke-OpSiteSql master 'BACKUP DATABASE @db TO DISK=@path WITH COPY_ONLY, CHECKSUM, COMPRESSION' @{db=$db;path=$file} 1800
    $null=Invoke-OpSiteSql master 'RESTORE VERIFYONLY FROM DISK=@path WITH CHECKSUM' @{path=$file} 1800
    $bytes=(Get-Item -LiteralPath $file).Length
    if (!$bytes) { throw "Empty backup: $file" }
    [pscustomobject]@{Kind='Database';Database=$db;Path=$file;Bytes=$bytes;Verified=$true}
}
