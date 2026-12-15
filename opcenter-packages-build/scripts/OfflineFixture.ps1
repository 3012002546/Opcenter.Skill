#requires -Version 5.1
# Minimal project definitions for the offline tests. No platform binaries are executed.
function New-OpTestSolution {
    param([Parameter(Mandatory)][string]$Path,
          [Parameter(Mandatory)][ValidateSet('Library','Project','ExtendedProject')][string]$Kind,
          [Parameter(Mandatory)][string]$Block, [switch]$Uninitialized)
    $parent=[IO.Path]::GetDirectoryName($Path)
    $null=New-Item -ItemType Directory -Path $parent -ErrorAction Stop
    $model=if($Kind -eq 'Library'){'Model.umproj'}else{'Model.pmproj'}
    $id=[guid]::NewGuid().ToString('B')
    $installer=[guid]::NewGuid().ToString('B')
    $type=[guid]::NewGuid().ToString('B')
    $dep=if(!$Uninitialized){
        "    ProjectSection(ProjectDependencies) = postProject`r`n        $id = $id`r`n    EndProjectSection"
    }
    @"
Microsoft Visual Studio Solution File, Format Version 12.00
Project("$type") = "Model", "$model", "$id"
EndProject
Project("$type") = "Installer", "Installer.iproj", "$installer"
$dep
EndProject
Global
    GlobalSection(SolutionConfigurationPlatforms) = preSolution
        Debug|Any CPU = Debug|Any CPU
    EndGlobalSection
    GlobalSection(ProjectConfigurationPlatforms) = postSolution
        $id.Debug|Any CPU.Build.0 = Debug|Any CPU
        $installer.Debug|Any CPU.Build.0 = Debug|Any CPU
    EndGlobalSection
EndGlobal
"@ -replace '\r?\n',"`r`n" | Set-Content -LiteralPath $Path -Encoding UTF8
    $hook=if(!$Uninitialized){
        '<Import Project="Siemens.SimaticIt.ReferenceManager.targets" /><Target Name="BeforeBuild"><CallTarget Targets="RestoreSimaticITUAFPackage" /></Target>'
    }
    @"
<Project>
  <PropertyGroup><ProjectGuid>$id</ProjectGuid><FunctionalBlockType>$Kind</FunctionalBlockType></PropertyGroup>
  $hook
</Project>
"@ -replace '\r?\n',"`r`n" | Set-Content -LiteralPath (Join-Path $parent $model) -Encoding UTF8
    @"
<Project>
  <PropertyGroup>
    <ProjectGuid>$installer</ProjectGuid>
    <FunctionalBlockPrefix>Example.Manufacturing</FunctionalBlockPrefix>
    <FunctionalBlockName>$Block</FunctionalBlockName>
    <FunctionalBlockVersion>01.00.00</FunctionalBlockVersion>
    <FunctionalBlockType>$Kind</FunctionalBlockType>
    <AutoDeployPackage>False</AutoDeployPackage>
  </PropertyGroup>
  <PropertyGroup Condition="'`$(Configuration)|`$(Platform)' == 'Debug|Any CPU'"><OutputPath>bin\Debug</OutputPath></PropertyGroup>
</Project>
"@ -replace '\r?\n',"`r`n" | Set-Content -LiteralPath (Join-Path $parent 'Installer.iproj') -Encoding UTF8
    $ref=if($Kind -ne 'Library'){
        '<functionalblock><name>Example.Manufacturing.Catalog</name><version>01.00.00</version><type>Library</type></functionalblock>'
    }
    "<referenceManager><functionalblocks>$ref</functionalblocks></referenceManager>" |
        Set-Content -LiteralPath (Join-Path $parent 'packages.reference') -Encoding UTF8
}
