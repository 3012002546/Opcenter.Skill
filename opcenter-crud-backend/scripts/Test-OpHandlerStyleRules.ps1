#requires -Version 5.1
[CmdletBinding()]
param([string]$RoslynBin=$PSHOME)
$ErrorActionPreference='Stop'
$check=Join-Path $PSScriptRoot 'Test-OpHandlerStyle.ps1'
$examples=Join-Path $PSScriptRoot '../assets/csharp'
$work=Join-Path ([IO.Path]::GetTempPath()) ('op-style-'+[guid]::NewGuid().ToString('N'))
$folder=New-Item -ItemType Directory -Path $work -ErrorAction Stop
try {
    $items=Get-ChildItem -LiteralPath $examples -File -Filter '*.cs'
    if ($items.Count -ne 7) { throw 'Expected three pairs and one shared helper.' }
    $extensions=Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '../assets/command-extensions') -Recurse -File -Filter '*.cs'
    if ($extensions.Count -ne 4) { throw 'Expected one pre-check and one post-action pair.' }
    $items+=$extensions
    $items | Copy-Item -Destination $folder.FullName
    $handler=Join-Path $work 'CreateTestEquipmentHandler.cs'
    $dispatch=Join-Path $work 'CreateTestEquipmentHandlerExecution.cs'
    $helper=Join-Path $work 'EquipmentRules.cs'
    $proj=Join-Path $work 'Example.csproj'
    $entries=($items | ForEach-Object { '<Compile Include="'+$_.Name+'" />' }) -join ''
    $xml='<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003"><ItemGroup>'+$entries+'</ItemGroup></Project>'
    [IO.File]::WriteAllText($proj,$xml)
    $parameters=@{Path=@($work,$helper);Project=$proj;RoslynBin=$RoslynBin}
    & $check @parameters
    & $check -Path $dispatch -RoslynBin $RoslynBin -ContractOnly
    Write-Output 'PASS eleven files, explicit Compile and reverse pair lookup'
    function Assert-StyleFailure($file,$before,$after,$rule) {
        $original=[IO.File]::ReadAllText($file)
        if (!$original.Contains($before)) { throw "Missing fixture for $rule" }
        try {
            [IO.File]::WriteAllText($file,$original.Replace($before,$after))
            $findings=@(& $check @parameters -ReportOnly)
            if ($rule -cnotin $findings.Rule) { throw "Undetected $rule" }
            Write-Output "PASS $rule"
        } finally { [IO.File]::WriteAllText($file,$original) }
    }
    $pre=Join-Path $work 'CheckStartOperationsHandler.cs'
    $preExec=Join-Path $work 'CheckStartOperationsHandlerExecution.cs'
    $post=Join-Path $work 'VerifyStartedEquipmentHandler.cs'
    $postExec=Join-Path $work 'VerifyStartedEquipmentHandlerExecution.cs'
    Assert-StyleFailure $pre 'private PreCheckResponse' 'private SetWorkOrderStatus.Response' 'Entry'
    Assert-StyleFailure $preExec 'IUnifiedSdkPreCheck' 'IUnifiedSdk' 'Dispatch'
    Assert-StyleFailure $preExec 'HandlerExecutionCategory.PreCheck' 'HandlerExecutionCategory.PostCommand' 'Extension'
    Assert-StyleFailure $preExec 'typeof(SetWorkOrderStatus)' 'typeof(CheckStartOperations)' 'Binding'
    Assert-StyleFailure $post 'SetWorkOrderStatus.Response response' 'Response response' 'Entry'
    Assert-StyleFailure $postExec '.Commands.VerifyStartedEquipment"' '.Commands.SetWorkOrderStatus"' 'Extension'
    Assert-StyleFailure $postExec 'GetBaseCommandType' 'GetCommandType' 'Dispatch'
    Assert-StyleFailure $postExec ', Response response' '' 'Binding'
    Assert-StyleFailure $postExec '(SetWorkOrderStatus.Response)response' '(Other.Response)response' 'Binding'
    $parameters.ReviewQueries=$true
    & $check @parameters
    Assert-StyleFailure $pre '== orderId' '== command.Id' 'QueryParameter'
    Assert-StyleFailure $post '== orderId' '== keys[0]' 'QueryExpression'
    Assert-StyleFailure $handler '== code' '== code.Trim()' 'QueryExpression'
    Assert-StyleFailure $handler 'x.Code == code' 'Matches(x.Code)' 'QueryExpression'
    $query='platform.Query<ITestEquipment>().Any(x => x.Code == code)'
    Assert-StyleFailure $handler $query 'platform.ProjectionQuery<ITestEquipment>().Where(x => x.Code == code || x.Id == id).Any()' 'ProjectionCondition'
    $original=[IO.File]::ReadAllText($handler)
    try {
        foreach ($safe in 'platform.Query<ITestEquipment>().Where(x => x.Code == code).ToList().Any(x => Matches(x.Code))',
                          'platform.Query<ITestEquipment>().AsEnumerable().Any(x => Matches(x.Code))',
                          'platform.Query<ITestEquipment>().Any(row => row.Code == code)',
                          'command.Items.Any(x => Matches(x.Code))') {
            [IO.File]::WriteAllText($handler,$original.Replace($query,$safe))
            & $check @parameters
        }
        Write-Output 'PASS query boundaries and lambda parameter scope'
    } finally { [IO.File]::WriteAllText($handler,$original) }
    $parameters.Remove('ReviewQueries')
    Assert-StyleFailure $handler '    public partial' '  public partial' 'Indent'
    Assert-StyleFailure $handler 'if (error != null)' 'if (error != null) return null;' 'MissingBraces'
    Assert-StyleFailure $handler 'var error =' 'var Error =' 'CamelCase'
    Assert-StyleFailure $handler 'platform.Submit' 'Platform.Submit' 'SdkCase'
    Assert-StyleFailure $handler 'platform.Submit(entity);' 'try { } catch { }' 'EmptyCatch'
    Assert-StyleFailure $handler 'platform.Submit(entity);' 'try { } catch (Exception ex) { throw ex; }' 'Rethrow'
    Assert-StyleFailure $handler 'platform.Submit(entity);' 'if (true) { platform.Submit(entity); }' 'BraceLine'
    Assert-StyleFailure $handler 'Response() {' 'Response {' 'Response'
    Assert-StyleFailure $handler '<summary>' '<remarks>' 'Summary'
    Assert-StyleFailure $handler '[HandlerEntryPoint]' '// [HandlerEntryPoint]' 'Entry'
    Assert-StyleFailure $handler 'platform.Submit(entity);' 'platform.Submit(; ' 'Syntax'
    Assert-StyleFailure $dispatch 'typeof(CreateTestEquipment)' 'typeof(Other)' 'Binding'
    Assert-StyleFailure $dispatch 'private IUnifiedSdk platform;' 'private IUnifiedSdk Platform;' 'Dispatch'
    Assert-StyleFailure $helper 'bool Authenticated' 'bool authenticated' 'PascalCase'
    Assert-StyleFailure $handler 'EquipmentErrorCodes.LoginRequired' '-1' 'ErrorLiteral'
    Assert-StyleFailure $helper 'MissingId = -1002' 'MissingId = -1001' 'DuplicateError'
    Assert-StyleFailure $helper 'MissingId = -1002' 'MissingId = -7' 'ErrorRange'
    Assert-StyleFailure $helper 'new TestEquipmentRow()' 'new TestEquipmentRow' 'Constructor'
    Assert-StyleFailure $proj '</ItemGroup>' '<Compile Include=".\EquipmentRules.cs" /></ItemGroup>' 'Compile'
    Assert-StyleFailure $proj '<Compile Include="EquipmentRules.cs" />' '' 'Compile'
    Rename-Item -LiteralPath $dispatch -NewName 'missing.txt'
    if ('MissingPair' -notin @(& $check @parameters -ReportOnly).Rule) { throw 'Undetected missing pair' }
    $blocked=$false
    try { $null=& $check @parameters } catch {
        if ($_.Exception.Message -notlike 'OP C# check failed*') { throw }
        $blocked=$true
    }
    if (!$blocked) { throw 'Did not block invalid code' }
    Write-Output 'PASS MissingPair and strict failure'
} finally {
    $canonical=[IO.Path]::GetFullPath($work)
    if ($canonical -eq $folder.FullName -and (Split-Path $canonical -Leaf) -match '^op-style-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $canonical -Force -Recurse
    }
}
