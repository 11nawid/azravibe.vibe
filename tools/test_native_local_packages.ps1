param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe packages ' + [guid]::NewGuid().ToString('N'))
$app = Join-Path $root 'consumer'
$lib = Join-Path $root 'Math library'
$src = Join-Path $app 'src'
New-Item -ItemType Directory -Path $src,$lib | Out-Null

function Run-Local([string[]]$Arguments) {
    $body = & $Compiler @Arguments
    [pscustomobject]@{ Exit = $LASTEXITCODE; Text = ($body -join ([string][char]10)).Trim() }
}
function Need([bool]$OK,[string]$Label,[string]$Details='') {
    if (-not $OK) { throw "$Label failed: $Details" }
    Write-Output "PASS $Label"
}

[IO.File]::WriteAllLines((Join-Path $lib 'azra.toml'), @('[package]','name = "multiplication"','version = "0.2.0"','entry = "library.vibe"'))
[IO.File]::WriteAllLines((Join-Path $lib 'library.vibe'), @('use "helper.vibe"','define double with value:','    give back product with value, 2'))
[IO.File]::WriteAllLines((Join-Path $lib 'helper.vibe'), @('define product with a, b:','    give back a * b'))
[IO.File]::WriteAllLines((Join-Path $src 'app.vibe'), @('use "math"','use "math/helper"','say double with 21'))
[IO.File]::WriteAllLines((Join-Path $src 'tests.vibe'), @('use "math"','test "local dependency":','    set answer to double with 21','    assert equals answer, 42'))
[IO.File]::WriteAllLines((Join-Path $src 'unsafe_path.vibe'), @('use "math/../../helper"','say "unexpected"'))

$oldPath = $env:PATH
$oldRegistry = $env:AZRA_REGISTRY
Push-Location $app
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:AZRA_REGISTRY = Join-Path $root 'unused registry'
    $r = Run-Local @('init','consumer')
    Need ($r.Exit -eq 0) 'initialize consumer' $r.Text
    [IO.File]::AppendAllLines((Join-Path $app 'azra.toml'), [string[]]@('# keep this comment','[dependencies] # local links','','[other]','metadata = "keep me"'))
    $r = Run-Local @('pkg','add','math','--path','../Math library')
    $manifest = [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))
    Need ($r.Exit -eq 0 -and $manifest.Contains('math = { path = "../Math library" }') -and $manifest.Contains('metadata = "keep me"') -and $manifest.Contains('# keep this comment')) 'add a sibling path without rewriting unrelated settings' $r.Text
    $r = Run-Local @('pkg','add','math','--path','../Math library')
    Need ($r.Exit -ne 0 -and $r.Text -like '*already exists*' -and $manifest -ceq [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))) 'reject a duplicate without changing the manifest' $r.Text
    $r = Run-Local @('pkg','add','gone','--path','../absent')
    Need ($r.Exit -ne 0 -and $r.Text -like '*manifest not found*' -and $manifest -ceq [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))) 'reject a missing dependency without changing the manifest' $r.Text
    $r = Run-Local @('pkg','tree')
    Need ($r.Exit -eq 0 -and $r.Text -like '*math -> multiplication@0.2.0*') 'show the linked package and version' $r.Text
    $r = Run-Local @('pkg','install')
    $lockPath = Join-Path $app 'azra.lock'
    Need ($r.Exit -eq 0 -and (Test-Path -LiteralPath $lockPath)) 'write a local dependency lockfile' $r.Text
    $lock = [IO.File]::ReadAllText($lockPath)
    Need ($lock.Contains('name = "math"') -and $lock.Contains('version = "0.2.0"') -and $lock.Contains('path = "../Math library"')) 'record deterministic alias, version and path' $lock
    $r = Run-Local @('pkg','install')
    Need ($r.Exit -eq 0 -and $lock -ceq [IO.File]::ReadAllText($lockPath)) 'repeat install is deterministic' $r.Text
    $r = Run-Local @('check','src/app.vibe')
    Need ($r.Exit -eq 0) 'check named entry and submodule from a nested project file' $r.Text
    $r = Run-Local @('run','src/app.vibe')
    Need ($r.Exit -eq 0 -and $r.Text -ceq '42') 'run project with the linked dependency' $r.Text
    $r = Run-Local @('test','src/tests.vibe')
    Need ($r.Exit -eq 0 -and $r.Text -like '*1 passed, 0 failed*') 'project test imports the package' $r.Text
    $r = Run-Local @('build','src/app.vibe','--out','standalone.exe')
    Need ($r.Exit -eq 0) 'build project with its linked dependency' $r.Text
    $result = & '.\standalone.exe'
    Need ($LASTEXITCODE -eq 0 -and ($result -join '').Trim() -ceq '42') 'standalone executable includes the package code' ($result -join ' ')
    $r = Run-Local @('run','src/unsafe_path.vibe')
    Need ($r.Exit -ne 0 -and $r.Text -like '*module not found*') 'reject traversal in a package submodule import' $r.Text
    [IO.File]::WriteAllText((Join-Path $app 'azra.toml'), $manifest.Replace('math = { path = "../Math library" }', 'math = "*"'))
    $r = Run-Local @('pkg','install')
    Need ($r.Exit -ne 0 -and $r.Text -like '*no matching offline package*' -and $lock -ceq [IO.File]::ReadAllText($lockPath)) 'reject unpublished registry dependency without replacing the valid lockfile' $r.Text
    [IO.File]::WriteAllText((Join-Path $app 'azra.toml'), $manifest)
    $r = Run-Local @('pkg','remove','absent')
    Need ($r.Exit -eq 0 -and $r.Text -like '*no such dependency*' -and $manifest -ceq [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))) 'an absent dependency is a no-op' $r.Text
    $r = Run-Local @('pkg','remove','math')
    $expected = $manifest -replace '(?m)^math = [^\r\n]*(\r?\n|$)', ''
    Need ($r.Exit -eq 0 -and $expected -ceq [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))) 'remove only the requested dependency line' ("expected: " + (ConvertTo-Json -Compress $expected) + " actual: " + (ConvertTo-Json -Compress ([IO.File]::ReadAllText((Join-Path $app 'azra.toml')))))
    $r = Run-Local @('check','src/app.vibe')
    Need ($r.Exit -ne 0 -and $r.Text -like '*module not found*') 'a removed alias no longer imports even before reinstall' $r.Text
    $r = Run-Local @('pkg','install')
    Need ($r.Exit -eq 0 -and -not [IO.File]::ReadAllText($lockPath).Contains('name = "math"')) 'install refreshes the lock after removal' $r.Text
    Need (Test-Path -LiteralPath (Join-Path $lib 'library.vibe')) 'remove does not delete the linked package'

} finally {
    $env:PATH = $oldPath
    $env:AZRA_REGISTRY = $oldRegistry
    Pop-Location
}
"Native offline package workflow passed: $root"
