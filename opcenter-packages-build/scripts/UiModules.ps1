#requires -Version 5.1
# OP 2307 standard UI application manifests. Never infer UI targets from a package prefix.
function Get-OpUiTargets($Config,$Packages) {
    if ('uiModules' -notin $Config.PSObject.Properties.Name) { return }
    if ($Config.uiModules -isnot [array] -or $Config.activeSolution -notmatch '^[\w-]+(\.[\w-]+)*$') {
        throw 'Expected uiModules array and an unambiguous Solution name.'
    }
    $tags=@($Config.solutions | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
    $seen=@{}
    foreach ($row in $Config.uiModules) {
        $fields='tag','plant','uiApp','module','screen'
        if (@($row.PSObject.Properties.Name | Where-Object { $_ -notin $fields }).Count) { throw 'Unknown uiModules field.' }
        foreach ($key in $fields) {
            if ($row.$key -isnot [string] -or $row.$key -notmatch '\A[\w-]+(\.[\w-]+)*\z') { throw "Invalid UI target $key" }
        }
        if ($row.tag -notin $tags) { throw "Unknown UI application tag: $($row.tag)" }
        if ($row.uiApp.StartsWith($Config.activeSolution+'.',[StringComparison]::OrdinalIgnoreCase)) {
            throw 'Use the UI application short name without the Solution prefix.'
        }
        $id=$row.plant+'/'+$row.uiApp+'/'+$row.module
        if ($seen.ContainsKey($id)) { throw "Duplicate UI target $id" }
        $seen[$id]=$true
        $match=@($Packages | Where-Object { $_.Tag -eq $row.tag })
        if (!$match.Count) { continue }
        if ($match.Count -ne 1 -or $match[0].PackageKind -ne 'Project') { throw "Expected an App for $id" }
        $row
    }
}

function Read-OpUiManifest($Config,$Version,$Target) {
    if ($Version -notmatch '^(\d+\.\d+)(?:\.\d+)?$') { throw 'Cannot resolve UI Solution version.' }
    $folder=$Matches[1]
    $name=$Config.activeSolution+'.'+$Target.uiApp
    $path=Join-Path $env:SITUnifiedSystemData "Engineering\Solutions\$($Config.activeSolution)\$folder\UI\apps\$($Target.plant)\$name.json"
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing UI manifest: $path" }
    $doc=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($doc.name -cne $name -or $doc.modules -isnot [array] -or $doc.menu -isnot [array]) { throw "Invalid UI manifest: $path" }
    $unique=@{}
    foreach ($item in $doc.modules) {
        if ($item -isnot [string] -or !$item -or $unique.ContainsKey($item)) { throw "Ambiguous module list: $path" }
        $unique[$item]=$true
    }
    if ($doc.modules -contains $Target.module -and $doc.modules -cnotcontains $Target.module) { throw 'UI module case mismatch.' }
    $doc
}

function Assert-OpUiMenu($Doc,$Target) {
    $matchesFound=@(foreach ($entry in $Doc.menu) {
        if ($entry.display -eq $false -or $entry.appDisplay -eq $false) { continue }
        if ($entry.id -ceq $Target.screen) { $entry }
        foreach ($child in $entry.contents) {
            if ($child.id -ceq $Target.screen -and $child.display -ne $false -and $child.appDisplay -ne $false) { $child }
        }
    })
    if ($Doc.modules -cnotcontains $Target.module -or $matchesFound.Count -ne 1) {
        throw "Missing module or unique visible menu entry: $($Target.module) / $($Target.screen)"
    }
}

function Test-OpUiPackage($Package,$Target) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead($Package.EngineeringZip)
    try {
        $path='ui/modules/'+$Target.module+'.json'
        $entries=@($zip.Entries | Where-Object { $_.FullName.Replace('\','/') -eq $path })
        if ($entries.Count -ne 1) { throw "Expected one module in selected App ZIP: $path" }
        $reader=[IO.StreamReader]::new($entries[0].Open())
        try { $doc=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
        if ($doc.name -cne $Target.module -or @($doc.states | Where-Object { $_.id -ceq $Target.screen }).Count -ne 1) {
            throw "UI module or Screen mismatch in $path"
        }
    } finally { $zip.Dispose() }
}
