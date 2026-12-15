#requires -Version 5.1
<#
.SYNOPSIS
Read-only verification of a ten-file Screen or a Model-Driven module and its resources.
Use a fresh matching VS PowerShell.
Pass the already attached Visual Studio DTE for a live Solution Explorer membership check.
#>
[CmdletBinding(DefaultParameterSetName='Screen')]
param(
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory,ParameterSetName='Screen')][string]$Spec,
    [string]$MSBuildBin,
    [string]$Configuration='Debug',
    [string]$Platform='AnyCPU',
    [object]$Dte,
    [Parameter(Mandatory,ParameterSetName='ModelDriven')][string]$ModelDrivenModule,
    [Parameter(ParameterSetName='ModelDriven')][string[]]$ResourceFiles
)
$ErrorActionPreference='Stop'
$proj=Get-Item -LiteralPath $Project
if ($proj.Name -notlike '*.UserInterface.csproj') { throw 'Invalid UI project.' }
if (!$MSBuildBin -and !$Dte) { throw 'Supply -MSBuildBin or a connected Visual Studio -Dte.' }
if ($PSCmdlet.ParameterSetName -eq 'ModelDriven') {
    $moduleFile=Get-Item -LiteralPath $ModelDrivenModule
    if ($moduleFile.Extension -ne '.mdui' -or $moduleFile.PSIsContainer) { throw 'Expected a final .mdui file.' }
    if (!$PSBoundParameters.ContainsKey('ResourceFiles')) {
        $resourceDir=Join-Path $moduleFile.Directory.Parent.FullName 'resources'
        $ResourceFiles=foreach ($locale in 'zh-CN','en-US') {
            Join-Path $resourceDir ($moduleFile.BaseName+'.'+$locale+'.json')
        }
    }
    $paths=@($moduleFile.FullName)+@($ResourceFiles)
} else {
    $c=Get-Content -LiteralPath $Spec -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($c.module -notmatch '^[a-z_]\w*$' -or $c.functionalBlock -notmatch '^[a-z_]\w*(\.[a-z_]\w*)*$') {
        throw 'Invalid module identity.'
    }
    $names=@('module.js',($c.module+'Screen-srv.js'))
    foreach ($view in 'list','select','add','edit') {
        $names+=@(($c.module+'Screen-'+$view+'-ctrl.js'),($c.module+'Screen-'+$view+'.html'))
    }
    $directory=Join-Path $proj.DirectoryName ($c.functionalBlock+'\modules\'+$c.module)
    $paths=foreach ($name in $names) { Join-Path $directory $name }
}
$prior=$env:MSBUILD_EXE_PATH
$collection=$null
try {
    if ($MSBuildBin) {
        $dll=(Get-Item -LiteralPath (Join-Path $MSBuildBin 'Microsoft.Build.dll')).FullName
        $engine=Get-Item -LiteralPath (Join-Path $MSBuildBin 'MSBuild.exe')
        $env:MSBUILD_EXE_PATH=$engine.FullName
        if ([Reflection.Assembly]::LoadFrom($dll).Location -ne $dll) { throw 'Start a fresh VS PowerShell.' }
        $props=[Collections.Generic.Dictionary[string,string]]::new()
        $props['Configuration']=$Configuration
        $props['Platform']=$Platform
        $props['VisualStudioVersion']=($engine.VersionInfo.FileMajorPart.ToString()+'.0')
        $collection=[Microsoft.Build.Evaluation.ProjectCollection]::new()
        $tools=@($collection.Toolsets | Where-Object { $_.ToolsPath.TrimEnd('\') -eq $engine.DirectoryName })
        if ($tools.Count -ne 1) { throw 'Cannot resolve the matching MSBuild toolset.' }
        $loaded=$collection.LoadProject($proj.FullName,$props,$tools[0].ToolsVersion)
        $items=@($loaded.GetItems('Content'))
    }
    $missing=@()
    foreach ($file in $paths) {
        $path=(Get-Item -LiteralPath $file).FullName
        $name=Split-Path $path -Leaf
        $evaluated='NotChecked'
        $member='NotChecked'
        if ($MSBuildBin) {
            $found=@($items | Where-Object { $_.GetMetadataValue('FullPath') -eq $path })
            $evaluated=($found.Count -eq 1 -and $found[0].GetMetadataValue('Visible') -ne 'false')
        }
        if ($Dte) {
            $item=$Dte.Solution.FindProjectItem($path)
            $member=($null -ne $item -and $item.ContainingProject.FullName -eq $proj.FullName)
        }
        if ($evaluated -eq $false -or $member -eq $false) { $missing+=$name }
        [pscustomobject]@{File=$name;MSBuildContent=$evaluated;VisualStudioMember=$member}
    }
    if ($missing.Count) { throw ('Screen files outside project: '+($missing -join ', ')) }
} finally {
    if ($collection) { $collection.UnloadAllProjects(); $collection.Dispose() }
    $env:MSBUILD_EXE_PATH=$prior
}
