#requires -Version 5.1
# Shared by the installed release entry points. No site data is stored in the skill.
function Get-OpSite {
    param([string]$Path,[string]$Root,[string]$ExpectedHash)
    if (!$Path) { $Path=$env:OP_SOLUTION_PROFILE }
    if (!$Path) { $Path=Join-Path $env:LOCALAPPDATA 'OpcenterSkills\solution.json' }
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing site configuration: $Path. Set OP_SOLUTION_PROFILE or -Profile." }
    $file=(Get-Item -LiteralPath $Path).FullName
    $raw=[IO.File]::ReadAllBytes($file)
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $digest=[BitConverter]::ToString($sha.ComputeHash($raw)).Replace('-','') } finally { $sha.Dispose() }
    if ($ExpectedHash -and $digest -ne $ExpectedHash) { throw 'Site profile changed during release.' }
    $cfg=[Text.Encoding]::UTF8.GetString($raw).TrimStart([char]0xfeff) | ConvertFrom-Json
    if ($cfg.scope -cne 'CurrentSolution' -or $cfg.machine -notmatch '^[\w.-]+$' -or
        [string]::IsNullOrWhiteSpace($cfg.activeSolution) -or $cfg.solutions -isnot [array] -or !$cfg.solutions.Count) {
        throw 'Expected CurrentSolution, management machine, activeSolution and ordered solutions.'
    }
    foreach ($key in $cfg.PSObject.Properties.Name) {
        if ($key -notin 'machine','scope','activeSolution','rollback','solutions','engineeringHashes','root',
            'services','healthUrl','engineeringDatabase','columns','uiModules') { throw "Unexpected profile key '$key'." }
    }
    if (!$Root -and $cfg.root) {
        $Root=[string]$cfg.root
        if (![IO.Path]::IsPathRooted($Root)) { $Root=Join-Path (Split-Path $file) $Root }
    }
    if ('services' -in $cfg.PSObject.Properties.Name) {
        if ($cfg.services -isnot [array]) { throw 'Expected services array.' }
        foreach ($service in $cfg.services) {
            if ($service -isnot [string] -or $service -notmatch '^[\w.$-]+$') { throw 'Invalid Windows service name.' }
        }
    }
    if ($cfg.healthUrl) {
        $uri=[uri]$cfg.healthUrl
        if (!$uri.IsAbsoluteUri -or $uri.UserInfo -or $uri.Fragment -or $uri.Query -or
            !($uri.Scheme -eq 'https' -or ($uri.Scheme -eq 'http' -and $uri.IsLoopback))) {
            throw 'Use a trusted HTTPS or loopback HTTP endpoint without credentials or query string.'
        }
    }
    if ($cfg.engineeringDatabase -and $cfg.engineeringDatabase -notmatch '^[\w.-]{1,128}$') { throw 'Invalid Engineering database.' }
    if ('columns' -in $cfg.PSObject.Properties.Name) {
        if ($cfg.columns -isnot [array]) { throw 'Expected columns array.' }
        foreach ($column in $cfg.columns) {
            foreach ($key in 'database','schema','table','column') {
                if ($column.$key -isnot [string] -or $column.$key -notmatch '^[\w.-]{1,128}$') { throw "Invalid column check: $key" }
            }
        }
    }
    [pscustomobject]@{Path=$file;Root=$Root;Config=$cfg;Hash=$digest}
}

# Exceptional local diagnostics that require a physical script. Never used by release entries.
function Invoke-OpTemporaryScript {
    [CmdletBinding()]
    param([Parameter(Mandatory)][scriptblock]$Body,[object[]]$ArgumentList=@())
    $path=Join-Path ([IO.Path]::GetTempPath()) ('op-once-'+[guid]::NewGuid().ToString('N')+'.ps1')
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
        try {
            $encoding=[Text.UTF8Encoding]::new($true)
            $bytes=$encoding.GetPreamble()+$encoding.GetBytes($Body.ToString())
            $stream.Write($bytes,0,$bytes.Length)
        } finally { $stream.Dispose() }
        & $path @ArgumentList
    } finally {
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -ErrorAction Stop }
    }
}

function Read-OpSolutionInfo {
    param([string]$Bin)
    Push-Location -LiteralPath $Bin
    try {
        $output=& (Join-Path $Bin 'SITUASolutionConf.exe') -command getsolutioninfo
        if ($LASTEXITCODE -ne 0) { throw "getsolutioninfo failed: $LASTEXITCODE" }
        $output -join "`n"
    } finally { Pop-Location }
}

function Invoke-OpSiteSql {
    param([string]$Database,[string]$Query,[hashtable]$Values=@{},[int]$Timeout=15)
    $builder=[Data.SqlClient.SqlConnectionStringBuilder]::new()
    $builder['Data Source']='localhost'
    $builder['Initial Catalog']=$Database
    $builder['Integrated Security']=$true
    $builder['Connect Timeout']=8
    $conn=[Data.SqlClient.SqlConnection]::new($builder.ConnectionString)
    try {
        $conn.Open()
        $cmd=$conn.CreateCommand()
        $cmd.CommandTimeout=$Timeout
        $cmd.CommandText=$Query
        foreach ($key in $Values.Keys) { $null=$cmd.Parameters.AddWithValue('@'+$key,[string]$Values[$key]) }
        $cmd.ExecuteScalar()
    } finally { $conn.Dispose() }
}

function Test-OpHttpStatus {
    param([string]$Url)
    $r=Invoke-WebRequest -Uri $Url -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 20 -ErrorAction Stop
    [int]$r.StatusCode
}
