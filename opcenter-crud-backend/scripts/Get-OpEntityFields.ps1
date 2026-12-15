#requires -Version 5.1
<#
.SYNOPSIS
Compare generated write contracts and public read models. Optional metadata is a local, exported OData v4 document.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$WriteAssembly,
    [Parameter(Mandatory)][string]$WriteType,
    [string]$PublicAssembly, [string]$PublicType,
    [string]$PlatformBin=$env:SITUnifiedVSToolingPlatformBin,
    [string[]]$Dependency=@(),
    [string[]]$ProposedField=@(),
    [string]$Metadata, [string]$EntitySet,
    [switch]$FailOnConflict
)
$ErrorActionPreference='Stop'
if ([bool]$PublicAssembly -ne [bool]$PublicType) { throw 'Specify both PublicAssembly and PublicType.' }
if ([bool]$Metadata -ne [bool]$EntitySet) { throw 'Specify both Metadata and EntitySet.' }
# Run in a fresh process. Only load trusted local assemblies and their known dependencies.
if ($PlatformBin) {
    foreach ($name in 'SimaticIT.DataModel','SimaticIT.Unified.Common','SimaticIT.Unified','SimaticIT.SDK.Diagnostics','SimaticIT.Handler','Siemens.SimaticIT.SystemData.Foundation','Siemens.SimaticIT.SystemData.Foundation.Types','Siemens.SimaticIT.SystemData.Foundation.ReadingModel') {
        $dll=Join-Path $PlatformBin ($name+'.dll')
        if (Test-Path -LiteralPath $dll) { $null=[Reflection.Assembly]::LoadFrom($dll) }
    }
}
foreach ($dll in $Dependency) { $null=[Reflection.Assembly]::LoadFrom((Get-Item -LiteralPath $dll).FullName) }
function Read-OpProperties($path,$typeName) {
    $asm=[Reflection.Assembly]::LoadFrom((Get-Item -LiteralPath $path).FullName)
    $type=$asm.GetType($typeName,$true)
    $sources=@($type)
    if ($type.IsInterface) { $sources+=@($type.GetInterfaces()) }
    $map=@{}
    foreach ($source in $sources) {
        foreach ($p in $source.GetProperties()) {
            if ($map.ContainsKey($p.Name)) { continue }
            $origin=if ($p.DeclaringType -eq $type) { 'Declared' } else { 'Inherited' }
            $clr='Unresolved'; $nullable='Unknown'; $setter=$null
            try {
                $pt=$p.PropertyType
                if ($null -ne $pt) {
                    $base=[Nullable]::GetUnderlyingType($pt)
                    if ($base) { $nullable='Yes'; $clr=$base.FullName }
                    else {
                        $clr=$pt.FullName
                        if ($pt.IsValueType) { $nullable='No' }
                    }
                    $setter=($null -ne $p.GetSetMethod())
                }
            } catch { Write-Warning "Unresolved type $typeName.$($p.Name). Check -Dependency." }
            $map[$p.Name]=[pscustomobject]@{ Source=$origin; DeclaredBy=$p.DeclaringType.FullName
                ClrType=$clr; Nullable=$nullable; PublicSetter=$setter }
        }
    }
    $map
}
$write=Read-OpProperties $WriteAssembly $WriteType
$public=@{}
if ($PublicAssembly) { $public=Read-OpProperties $PublicAssembly $PublicType }
$odata=@{}
if ($Metadata) {
    $xml=[xml]::new()
    $xml.XmlResolver=$null
    $xml.Load((Get-Item -LiteralPath $Metadata).FullName)
    $sets=@($xml.SelectNodes("//*[local-name()='EntitySet']") | Where-Object { $_.GetAttribute('Name') -ceq $EntitySet })
    if ($sets.Count -ne 1) { throw "Expected one EntitySet $EntitySet" }
    $name=$sets[0].GetAttribute('EntityType')
    if (!$name) { throw 'Missing EntityType in metadata' }
    $seen=@{}
    while ($name) {
        if ($seen[$name]) { throw 'Circular EDM base type' }
        $seen[$name]=$true
        $types=@($xml.SelectNodes("//*[local-name()='EntityType']") | Where-Object {
            $suffix='.'+$_.GetAttribute('Name')
            ($_.ParentNode.GetAttribute('Namespace')+$suffix) -ceq $name -or ($_.ParentNode.GetAttribute('Alias')+$suffix) -ceq $name
        })
        if ($types.Count -ne 1) { throw "Unresolved EDM type $name" }
        foreach ($p in $types[0].SelectNodes("./*[local-name()='Property']")) {
            $odata[$p.GetAttribute('Name')]=[pscustomobject]@{ EdmType=$p.GetAttribute('Type'); Nullable=($p.GetAttribute('Nullable') -ne 'false') }
        }
        $name=$types[0].GetAttribute('BaseType')
    }
}
$conflicts=@()
foreach ($key in (@($write.Keys)+@($public.Keys)+@($odata.Keys)+@($ProposedField) | Sort-Object -Unique)) {
    $inherited=$write[$key].Source -eq 'Inherited' -or $public[$key].Source -eq 'Inherited'
    $collision=$key -in $ProposedField -and ($inherited -or $write.ContainsKey($key) -or $public.ContainsKey($key) -or $odata.ContainsKey($key))
    if ($collision) { $conflicts+=$key }
    [pscustomobject]@{ Name=$key; Write=$write[$key]; Public=$public[$key]; Inherited=$inherited
        ODataStatus=if (!$Metadata) { 'Unverified' } elseif ($odata.ContainsKey($key)) { 'Listed' } else { 'Absent' }
        OData=$odata[$key]; ProposedConflict=$collision }
}
if ($FailOnConflict -and $conflicts.Count) { throw "Existing or inherited fields: $($conflicts -join ', ')" }
