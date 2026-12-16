param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe snapshot ' + [guid]::NewGuid().ToString('N'))
$project = Join-Path $root 'project'
[IO.Directory]::CreateDirectory($project) | Out-Null
$file = Join-Path $project 'editor example.vibe'
$snapshot = Join-Path $root 'unsaved text.vibe'
try {
    [IO.File]::WriteAllLines((Join-Path $project 'helper.vibe'), @('define answer:', '    give back 42'))
    [IO.File]::WriteAllText($file, 'say 7')
    $before = (Get-FileHash -LiteralPath $file).Hash
    [IO.File]::WriteAllLines($snapshot, @('use "helper.vibe"', 'say answer'))
    $ok = & $exe check --source $file $snapshot
    if ($LASTEXITCODE -ne 0 -or ($ok -join '') -notmatch '^ok:') { throw "Unsaved imports did not resolve from the original file: $ok" }
    [IO.File]::WriteAllLines($snapshot, @('use "helper.vibe"', 'set broken to'))
    $diagnostic = & $exe check --source $file $snapshot
    if ($LASTEXITCODE -eq 0 -or ($diagnostic -join '') -notmatch ([regex]::Escape($file) + ':2: error:')) {
        throw "Diagnostic did not point to the original file and line: $diagnostic"
    }
    if ((Get-FileHash -LiteralPath $file).Hash -cne $before) { throw 'The compiler changed the saved source.' }
    [IO.File]::WriteAllText($snapshot, '')
    & $exe check --source $file $snapshot
    if ($LASTEXITCODE -ne 0) { throw 'An empty document should be valid.' }
    'PASS unsaved buffers resolve imports, preserve source files, and report original locations'
} finally {
    foreach ($path in @($file, $snapshot, (Join-Path $project 'helper.vibe'))) {
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
    }
    if (Test-Path -LiteralPath $project) { [IO.Directory]::Delete($project) }
    if (Test-Path -LiteralPath $root) { [IO.Directory]::Delete($root) }
}
