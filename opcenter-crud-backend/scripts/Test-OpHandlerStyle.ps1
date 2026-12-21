#requires -Version 5.1
<#
.SYNOPSIS
Read-only Roslyn syntax review for OP commands, pre-checks, post-actions and reading functions.
.DESCRIPTION
Use pwsh 7 or supply the matching VS Roslyn directory. No project build, rewriting or package install.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][string[]]$Path,
    [string]$Project,
    [string]$RoslynBin=$PSHOME,
    [ValidateNotNullOrEmpty()][string]$ErrorCodePattern='^-[1-9]\d{3}$',
    [switch]$ContractOnly,
    [switch]$ReviewQueries,
    [switch]$ReportOnly
)
$ErrorActionPreference='Stop'
if (!('Microsoft.CodeAnalysis.CSharp.CSharpSyntaxTree' -as [type])) {
    foreach ($name in 'System.Collections.Immutable','System.Reflection.Metadata','Microsoft.CodeAnalysis','Microsoft.CodeAnalysis.CSharp') {
        $dll=Join-Path $RoslynBin ($name+'.dll')
        if (Test-Path -LiteralPath $dll -PathType Leaf) { $null=[Reflection.Assembly]::LoadFrom((Get-Item -LiteralPath $dll).FullName) }
    }
}
if (!('Microsoft.CodeAnalysis.CSharp.CSharpSyntaxTree' -as [type])) { throw 'Run with PowerShell 7 (pwsh) or provide -RoslynBin.' }

$issues=[Collections.Generic.List[object]]::new()
function Add-StyleIssue($file,[int]$line,$rule,$message) {
    $issues.Add([pscustomobject]@{Path=$file;Line=$line;Rule=$rule;Message=$message})
}
function Get-StyleLine($node) {
    if (!$node) { return 1 }
    return 1+$node.GetLocation().GetLineSpan().StartLinePosition.Line
}
function Get-StyleText($node) {
    if (!$node) { return '' }
    return (($node.DescendantTokens() | ForEach-Object { $_.Text }) -join '')
}
function Test-QueryChain($file,$source) {
    # Walk the fluent receiver only. Stop before LINQ to Objects or a scalar result.
    $projection=$source.Expression.Name.Identifier.ValueText -ceq 'ProjectionQuery'
    $call=$source
    while ($call.Parent -is [Microsoft.CodeAnalysis.CSharp.Syntax.MemberAccessExpressionSyntax] -and
           $call.Parent.Parent -is [Microsoft.CodeAnalysis.CSharp.Syntax.InvocationExpressionSyntax]) {
        $call=$call.Parent.Parent
        $op=$call.Expression.Name.Identifier.ValueText
        if ($op -cin 'ToList','ToArray','AsEnumerable','ToDictionary','ToLookup','ToHashSet') { break }
        foreach ($argument in $call.ArgumentList.Arguments) {
            $lambda=$argument.Expression
            if ($lambda -isnot [Microsoft.CodeAnalysis.CSharp.Syntax.LambdaExpressionSyntax]) { continue }
            $names=if ($lambda -is [Microsoft.CodeAnalysis.CSharp.Syntax.SimpleLambdaExpressionSyntax]) {
                $lambda.Parameter.Identifier.ValueText
            } else { foreach ($p in $lambda.ParameterList.Parameters) { $p.Identifier.ValueText } }
            foreach ($part in $lambda.Body.DescendantNodesAndSelf()) {
                $kind=$part.GetType().Name
                if ($kind -in 'InvocationExpressionSyntax','ElementAccessExpressionSyntax') {
                    Add-StyleIssue $file (Get-StyleLine $part) 'QueryExpression' "Review $op method/indexer translation or move computation outside the query."
                } elseif ($kind -eq 'MemberAccessExpressionSyntax' -and
                          $part.Expression.ToString() -cin 'command','readingFunction','row','DateTime','DateTimeOffset' -and
                          $part.Expression.ToString() -cnotin $names) {
                    Add-StyleIssue $file (Get-StyleLine $part) 'QueryParameter' "Extract the external value before $op."
                } elseif ($projection -and $kind -eq 'BinaryExpressionSyntax' -and $part.OperatorToken.Text -in '&&','||') {
                    Add-StyleIssue $file (Get-StyleLine $part) 'ProjectionCondition' 'Check database boundaries and predicate translation. Chained Where means AND only.'
                }
            }
        }
        if ($op -cnotin 'Where','Select','Include','OrderBy','OrderByDescending','ThenBy','ThenByDescending','Skip','Take','Distinct','GroupBy','SelectMany','Join','GroupJoin','AsQueryable') { break }
    }
}
function Test-StyleLayout($file,$raw,$root) {
    $n=0
    $lines=$raw -split '\r?\n'
    foreach ($line in $lines) {
        $n++
        if ($line -match '^\s*\t|[ \t]+$' -or ($line.Trim() -and (($line.Length-$line.TrimStart().Length)%4))) {
            Add-StyleIssue $file $n 'Indent' 'Four-space indentation, no leading tabs or trailing whitespace.'
        }
    }
    foreach ($node in $root.DescendantNodes()) {
        $kind=$node.GetType().Name
        if ($ReviewQueries -and $kind -eq 'InvocationExpressionSyntax' -and
            $node.Expression -is [Microsoft.CodeAnalysis.CSharp.Syntax.MemberAccessExpressionSyntax] -and
            $node.Expression.Name.Identifier.ValueText -cin 'Query','ProjectionQuery' -and
            $node.Expression.Expression.ToString() -cmatch '^(this\.)?[pP]latform$') {
            Test-QueryChain $file $node
        }
        $n=Get-StyleLine $node
        if ($kind -in 'BlockSyntax','ClassDeclarationSyntax','NamespaceDeclarationSyntax','SwitchStatementSyntax') {
            $open=$node.OpenBraceToken.GetLocation().GetLineSpan().StartLinePosition.Line
            $close=$node.CloseBraceToken.GetLocation().GetLineSpan().StartLinePosition.Line
            if ($open -eq $close -or $lines[$open].ToString().Trim() -ne '{' -or
                $lines[$close].ToString().Trim() -notmatch '^\}[;,]?$') {
                Add-StyleIssue $file ($open+1) 'BraceLine' 'Use Allman braces for declarations and blocks.'
            }
        }
        if ($kind -in 'IfStatementSyntax','ForStatementSyntax','ForEachStatementSyntax','WhileStatementSyntax','DoStatementSyntax','UsingStatementSyntax','LockStatementSyntax','ElseClauseSyntax') {
            if ($node.Statement.GetType().Name -ne 'BlockSyntax' -and !($kind -eq 'ElseClauseSyntax' -and $node.Statement.GetType().Name -eq 'IfStatementSyntax')) {
                Add-StyleIssue $file $n 'MissingBraces' 'Enclose even a single statement in braces.'
            }
        }
        if ($kind -eq 'CatchClauseSyntax' -and $node.Block.Statements.Count -eq 0) {
            Add-StyleIssue $file $n 'EmptyCatch' 'Handle the exception or propagate it.'
        }
        if ($kind -eq 'ThrowStatementSyntax' -and $node.Expression -and $node.Expression.GetType().Name -eq 'IdentifierNameSyntax') {
            $catchNode=$node.Ancestors() | Where-Object { $_.GetType().Name -eq 'CatchClauseSyntax' } | Select-Object -First 1
            if ($catchNode -and $node.Expression.ToString() -ceq $catchNode.Declaration.Identifier.ValueText) {
                Add-StyleIssue $file $n 'Rethrow' 'Use throw; to preserve the original stack.'
            }
        }
        if ($kind -in 'ClassDeclarationSyntax','MethodDeclarationSyntax' -and $node.Identifier.ValueText -cnotmatch '^[A-Z]') {
            Add-StyleIssue $file $n 'PascalCase' 'Use PascalCase for classes and methods.'
        }
        if (($kind -eq 'VariableDeclaratorSyntax' -and $node.Parent.Parent.GetType().Name -eq 'LocalDeclarationStatementSyntax' -and
             $node.Parent.Parent.Modifiers.ToString() -notmatch '\bconst\b') -or $kind -eq 'ParameterSyntax') {
            if ($node.Identifier.ValueText -cnotmatch '^[a-z]') { Add-StyleIssue $file $n 'CamelCase' 'Use camelCase for parameters and local variables.' }
        }
        if ($kind -eq 'ObjectCreationExpressionSyntax' -and $node.Type.ToString() -cmatch '(^|\.)ExecutionError$' -and $node.ArgumentList.Arguments.Count) {
            $arg=Get-StyleText $node.ArgumentList.Arguments[0].Expression
            if ($arg -match '^[-+]?\d') {
                Add-StyleIssue $file $n 'ErrorLiteral' 'Use a named business error code instead of an inline number.'
            }
        }
        if ($kind -eq 'ClassDeclarationSyntax' -and $node.Identifier.ValueText -cmatch 'ErrorCodes$') {
            $known=@{}
            foreach ($field in $node.Members) {
                if ($field.GetType().Name -ne 'FieldDeclarationSyntax' -or
                    $field.Modifiers.ToString() -notmatch '\bconst\b' -or $field.Declaration.Type.ToString() -ne 'int') { continue }
                foreach ($var in $field.Declaration.Variables) {
                    $code=Get-StyleText $var.Initializer.Value
                    if ($code -notmatch $ErrorCodePattern) {
                        Add-StyleIssue $file (Get-StyleLine $var) 'ErrorRange' "Expected a business code matching $ErrorCodePattern."
                    } elseif ($known.ContainsKey($code)) {
                        Add-StyleIssue $file (Get-StyleLine $var) 'DuplicateError' "Code $code already assigned to $($known[$code])."
                    }
                    $known[$code]=$var.Identifier.ValueText
                }
            }
        }
        if ($kind -eq 'ObjectCreationExpressionSyntax' -and !$node.ArgumentList) {
            $rule=if ($node.Type.ToString() -cmatch '\.Response$') { 'Response' } else { 'Constructor' }
            Add-StyleIssue $file $n $rule 'Use explicit constructor parentheses before an initializer.'
        }
    }
}

function Test-StylePair($file,$business,$executor) {
    $name=[IO.Path]::GetFileNameWithoutExtension($file) -creplace 'Handler$',''
    $shell=$name+'HandlerShell'
    $target=$name+'Handler'
    $execFile=$file.Substring(0,$file.Length-3)+'Execution.cs'
    $a=$business.Members[0]
    $b=$executor.Members[0]
    if (!$a -or !$b -or $a.GetType().Name -ne 'NamespaceDeclarationSyntax' -or $b.GetType().Name -ne 'NamespaceDeclarationSyntax' -or
        $a.Name.ToString() -cne $b.Name.ToString()) {
        Add-StyleIssue $file 1 'Namespace' 'Both halves must use the same block namespace.'
        return
    }
    $classes=@()
    foreach ($ns in @($a,$b)) {
        $found=@($ns.Members | Where-Object { $_.Identifier.ValueText -ceq $shell -and $_.GetType().Name -eq 'ClassDeclarationSyntax' })
        if ($found.Count -ne 1 -or $found[0].Modifiers.ToString() -cnotmatch '\bpublic\s+partial\b') {
            Add-StyleIssue $file 1 'Shell' "Expected public partial class $shell in both files."
            return
        }
        $classes+=$found[0]
    }
    $impl,$dispatcher=$classes
    $iface=Get-StyleText $dispatcher.BaseList
    $sdk='IUnifiedSdk'; $field='platform'; $arg='command'; $inputType='ICommand'
    $registration='GetCommandType'; $response='Response'; $returnType="$name.Response"
    $baseType=$name; $category=''; $extraEntry=''; $extraCast=''
    $suffix='.Commands'
    switch -CaseSensitive ($iface) {
        ':ICommandHandler' {}
        ':ICompositeCommandHandler' { $sdk='IUnifiedSdkComposite' }
        ':IPreCheckHandler' { $category='PreCheck'; $sdk='IUnifiedSdkPreCheck' }
        ':IPostCommandHandler' { $category='PostCommand' }
        ':IReadingFunctionHandler' {
            $sdk='IUnifiedSdkReadingFunction'; $field='Platform'; $arg='readingFunction'; $inputType='IReadingFunction'
            $registration='GetReadingFunctionType'; $response='FunctionResponse'
            $returnType="FunctionResponse<$name.FunctionResponse>"; $suffix='.ReadingFunctions'
        }
        default { Add-StyleIssue $execFile (Get-StyleLine $dispatcher) 'Interface' "Unexpected handler interface $iface"; return }
    }
    if (!$a.Name.ToString().EndsWith($suffix,[StringComparison]::Ordinal)) {
        Add-StyleIssue $file (Get-StyleLine $a) 'Namespace' "Expected namespace ending with $suffix"
    }
    $classAttrs=($impl.AttributeLists | ForEach-Object { Get-StyleText $_ }) -join ''
    if (!$classAttrs.Contains('[Handler(HandlerCategory.BasicMethod)]')) {
        Add-StyleIssue $file (Get-StyleLine $impl) 'Handler' 'Missing Handler(HandlerCategory.BasicMethod).'
    }
    $entry=@($impl.Members | Where-Object {
        $_.GetType().Name -eq 'MethodDeclarationSyntax' -and
        (($_.AttributeLists | ForEach-Object { Get-StyleText $_ }) -join '').Contains('[HandlerEntryPoint]')
    })
    if ($category) {
        $registration='GetBaseCommandType'
        $fullName=$a.Name.ToString()+'.'+$name
        $binding='[HandlerExecution("'+$fullName+'",HandlerExecutionCategory.'+$category+')]'
        $attrs=($dispatcher.AttributeLists | ForEach-Object { Get-StyleText $_ }) -join ''
        if (!$attrs.Contains($binding)) {
            Add-StyleIssue $execFile (Get-StyleLine $dispatcher) 'Extension' "Expected $binding"
        }
        if ($entry.Count -ne 1 -or !$entry[0].ParameterList.Parameters.Count) {
            Add-StyleIssue $file (Get-StyleLine $impl) 'Entry' 'Expected one entry with a base command parameter.'
            return
        }
        $baseType=Get-StyleText $entry[0].ParameterList.Parameters[0].Type
        if ($category -eq 'PreCheck') {
            $returnType='PreCheckResponse'
        } else {
            $returnType="$baseType.Response"
            $extraEntry=','+$returnType+'response'
            $extraCast=",($returnType)response"
        }
    }
    $signature="($baseType$arg$extraEntry)"
    if ($entry.Count -ne 1 -or $entry[0].Identifier.ValueText -cne $target -or
        $entry[0].Modifiers.ToString() -cne 'private' -or (Get-StyleText $entry[0].ReturnType) -cne $returnType -or
        (Get-StyleText $entry[0].ParameterList) -cne $signature) {
        Add-StyleIssue $file (Get-StyleLine $impl) 'Entry' "Expected private $returnType $target$signature with HandlerEntryPoint."
    } elseif (!$ContractOnly) {
        $doc=$entry[0].GetLeadingTrivia().ToFullString() -replace '(?m)^\s*///\s*',''
        if ($doc -notmatch '(?s)<summary>\s*[^<\s].*?</summary>') {
            Add-StyleIssue $file (Get-StyleLine $entry[0]) 'Summary' 'Document business intent in an XML summary.'
        }
        foreach ($member in $entry[0].DescendantNodes()) {
            if ($member.GetType().Name -eq 'MemberAccessExpressionSyntax' -and $member.Expression.ToString() -ieq 'platform' -and
                $member.Expression.ToString() -cne $field) {
                Add-StyleIssue $file (Get-StyleLine $member) 'SdkCase' "Use $field for this handler."
            }
        }
    }
    $execute=@($dispatcher.Members | Where-Object { $_.Identifier.ValueText -ceq 'Execute' })
    $getter=@($dispatcher.Members | Where-Object { $_.Identifier.ValueText -ceq $registration })
    $fields=@($dispatcher.Members | Where-Object { $_.GetType().Name -eq 'FieldDeclarationSyntax' })
    if ($fields.Count -ne 1 -or (Get-StyleText $fields[0]) -cne "private$sdk$field;" -or $execute.Count -ne 1 -or
        $getter.Count -ne 1 -or $dispatcher.Members.Count -ne 3) {
        Add-StyleIssue $execFile (Get-StyleLine $dispatcher) 'Dispatch' "Expected one $sdk field, Execute and $registration only."
        return
    }
    $params=$execute[0].ParameterList.Parameters
    $post=$category -eq 'PostCommand'
    if ($params.Count -ne (2+[int]$post) -or ($post -and (Get-StyleText $params[2]) -cne 'Responseresponse')) {
        Add-StyleIssue $execFile (Get-StyleLine $execute[0]) 'Binding' "Unexpected Execute parameters for $iface"
        return
    }
    $sdkArg=$params[0].Identifier.ValueText
    $expectedBody='{'+$field+'='+$sdkArg+';return'+$target+'(('+ $baseType +')'+$arg+$extraCast+');}'
    $body=(Get-StyleText $execute[0].Body).Replace('this.','')
    if ((Get-StyleText $params[0].Type) -cne $sdk -or
        (Get-StyleText $params[1]) -cne "$inputType$arg" -or (Get-StyleText $execute[0].ReturnType) -cne $response -or
        $execute[0].Modifiers.ToString() -cne 'public' -or $body -cne $expectedBody -or
        $getter[0].Modifiers.ToString() -cne 'public' -or $getter[0].ParameterList.Parameters.Count -ne 0 -or
        (Get-StyleText $getter[0].ReturnType) -cnotin 'global::System.Type','System.Type','Type' -or
        (Get-StyleText $getter[0].Body) -cne "{returntypeof($baseType);}") {
        Add-StyleIssue $execFile (Get-StyleLine $execute[0]) 'Binding' "Check SDK injection, dispatch cast and typeof($baseType)."
    }
}

$files=@{}
foreach ($source in $Path) {
    $item=Get-Item -LiteralPath $source
    if ($item.PSIsContainer) {
        $items=Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Filter '*.cs' | Where-Object {
            $_.Name -cmatch 'Handler(Execution)?\.cs$' -and $_.FullName.Substring($item.FullName.Length) -notmatch '[\\/](bin|obj|packages|\.git)[\\/]'
        }
        if (!$items) { throw "No handler sources in $source" }
    } else { $items=$item }
    foreach ($current in $items) {
        $full=$current.FullName
        if ($current.Extension -ne '.cs') { throw "Expected .cs file: $full" }
        $files[$full]=$true
        if ($full -cmatch 'Handler(Execution)?\.cs$') {
            foreach ($end in 'Handler.cs','HandlerExecution.cs') {
                $pair=$full -creplace 'Handler(Execution)?\.cs$',$end
                if (Test-Path -LiteralPath $pair -PathType Leaf) { $files[$pair]=$true }
                else { Add-StyleIssue $full 1 'MissingPair' "Missing $pair" }
            }
        } elseif ($ContractOnly) { throw "ContractOnly requires Handler files: $full" }
    }
}
if (!$files.Count) { throw 'No handler sources found.' }
if ($Project) {
    $proj=Get-Item -LiteralPath $Project
    $xml=[xml]::new()
    $xml.XmlResolver=$null
    $xml.Load($proj.FullName)
    $includes=@{}
    foreach ($node in $xml.SelectNodes("//*[local-name()='Compile'][@Include]")) {
        $include=$node.GetAttribute('Include')
        if ($include -match '[*?$]') { continue }
        $key=[IO.Path]::GetFullPath([IO.Path]::Combine($proj.DirectoryName,$include.Replace('\',[IO.Path]::DirectorySeparatorChar)))
        $includes[$key]=1+[int]$includes[$key]
    }
    foreach ($file in $files.Keys) {
        if ($includes[$file] -ne 1) { Add-StyleIssue $file 1 'Compile' "Require exactly one explicit Compile Include in $Project" }
    }
}
$roots=@{}
foreach ($file in @($files.Keys | Sort-Object)) {
    $raw=[IO.File]::ReadAllText($file)
    $tree=[Microsoft.CodeAnalysis.CSharp.CSharpSyntaxTree]::ParseText($raw)
    $errors=@($tree.GetDiagnostics() | Where-Object { $_.Severity -eq 'Error' })
    if ($errors.Count) {
        foreach ($diag in $errors) {
            Add-StyleIssue $file (1+$diag.Location.GetLineSpan().StartLinePosition.Line) 'Syntax' $diag.ToString()
        }
        continue
    }
    $root=$tree.GetRoot()
    if (!$ContractOnly -and $file -cnotmatch 'HandlerExecution\.cs$') { Test-StyleLayout $file $raw $root }
    $roots[$file]=$root
}
foreach ($file in $roots.Keys | Sort-Object) {
    if ($file -cnotmatch 'Handler\.cs$') { continue }
    $pair=$file -creplace 'Handler\.cs$','HandlerExecution.cs'
    if ($roots.ContainsKey($pair)) { Test-StylePair $file $roots[$file] $roots[$pair] }
}
Write-Verbose "Scanned $($files.Count) files, $($issues.Count) issue(s)."
$issues.ToArray()
if ($issues.Count -and !$ReportOnly) { throw "OP C# check failed: $($issues.Count) issue(s)." }
