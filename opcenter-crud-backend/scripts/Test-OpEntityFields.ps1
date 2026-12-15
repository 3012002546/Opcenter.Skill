#requires -Version 5.1
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('op-fields-'+[guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($root)
$dll=Join-Path $root 'Example.dll'
Add-Type -OutputAssembly $dll -TypeDefinition @'
namespace Example {
    public interface IBase { System.Guid Id {get;} byte[] OptimisticVersion {get;} }
    public interface IAsset : IBase { decimal? Price {get;set;} }
    public class PublicBase { public System.Guid Id {get;set;} }
    public class Asset : PublicBase { public decimal? Price {get;set;} }
}
'@
$xml=Join-Path $root 'metadata.xml'
@'
<Schema Namespace="Example" Alias="E" xmlns="http://docs.oasis-open.org/odata/ns/edm">
  <EntityType Name="Base"><Property Name="Id" Type="Edm.Guid" Nullable="false"/></EntityType>
  <EntityType Name="Asset" BaseType="E.Base"><Property Name="Price" Type="Edm.Decimal"/></EntityType>
  <EntityContainer Name="Container"><EntitySet Name="Assets" EntityType="Example.Asset"/></EntityContainer>
</Schema>
'@ | Set-Content -LiteralPath $xml -Encoding UTF8
$script=Join-Path $PSScriptRoot 'Get-OpEntityFields.ps1'
$opts=@{ WriteAssembly=$dll; WriteType='Example.IAsset'; PublicAssembly=$dll; PublicType='Example.Asset'
    ProposedField=@('Id','NewField'); PlatformBin='' }
$r=@(& $script @opts)
if (($r|Where-Object ProposedConflict).Name -ne 'Id' -or ($r|Where-Object Name -eq 'Price').Write.Nullable -ne 'Yes' -or
    ($r | Where-Object Name -eq 'Id').ODataStatus -ne 'Unverified') { throw 'Invalid field report' }
$r=@(& $script @opts -Metadata $xml -EntitySet Assets)
if (($r|Where-Object Name -eq 'Id').OData.EdmType -ne 'Edm.Guid' -or ($r|Where-Object Name -eq 'OptimisticVersion').ODataStatus -ne 'Absent') {
    throw 'Wrong EDM base type or exposed columns'
}
$failed=$false
try { $null=& $script @opts -FailOnConflict } catch { $failed=$_.Exception.Message -like '*inherited fields*' }
if (!$failed) { throw 'Duplicate was allowed' }
"PASS inheritance, CLR nullability, duplicate field and OData metadata. Fixture: $root"
