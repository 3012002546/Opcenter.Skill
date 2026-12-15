#requires -Version 5.1
# Offline DTE fixture. No access to Visual Studio or a real project.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$entry=Join-Path $PSScriptRoot 'Test-OpScreenMembership.ps1'
$root=Join-Path ([IO.Path]::GetTempPath()) ('op-vs-test-'+[guid]::NewGuid().ToString('N'))
$work=New-Item -ItemType Directory -Path $root
try {
    $project=Join-Path $root 'Demo.UserInterface.csproj'
    $module=Join-Path $root 'Demo/modules/Demo.List.mdui'
    $paths=@($module,(Join-Path $root 'Demo/resources/Demo.List.zh-CN.json'),(Join-Path $root 'Demo/resources/Demo.List.en-US.json'))
    $xml=foreach ($path in $paths) {
        $null=[IO.Directory]::CreateDirectory((Split-Path $path))
        [IO.File]::WriteAllText($path,'{}')
        '<Content Include="'+$path.Substring($root.Length+1)+'" />'
    }
    [IO.File]::WriteAllText($project,('<Project><ItemGroup>'+($xml -join '')+'</ItemGroup></Project>'))
    $sourceHash=(Get-FileHash $project).Hash
    $solution=[pscustomobject]@{Missing='';Owner=$project}
    $solution | Add-Member ScriptMethod FindProjectItem {
        param($file)
        if ($file -eq $this.Missing) { return $null }
        [pscustomobject]@{ContainingProject=[pscustomobject]@{FullName=$this.Owner}}
    }
    $opts=@{Project=$project;ModelDrivenModule=$module;Dte=[pscustomobject]@{Solution=$solution}}
    $result=@(& $entry @opts)
    if ($result.Count -ne 3 -or @($result | Where-Object { $_.VisualStudioMember -ne $true -or $_.MSBuildContent -ne 'NotChecked' }).Count) {
        throw 'Incorrect DTE-only result'
    }
    foreach ($file in ($paths+@('wrong-project'))) {
        $solution.Missing=$file
        if ($file -eq 'wrong-project') { $solution.Owner='Other.UserInterface.csproj' }
        try {
            $null=& $entry @opts
            throw "Missed membership failure $file"
        } catch {
            if ($_.Exception.Message -notlike 'Screen files outside project:*') { throw }
        }
    }
    if ((Get-FileHash $project).Hash -ne $sourceHash) { throw 'Read-only test changed the project' }
    'PASS Model-Driven project membership, missing module or resources, wrong project, independent VS result'
} finally {
    if ($work.FullName -eq [IO.Path]::GetFullPath($root) -and $work.Name -match '^op-vs-test-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $work.FullName -Recurse -Force
    }
}
