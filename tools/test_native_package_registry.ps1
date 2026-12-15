param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path (Split-Path -Parent $PSScriptRoot) ('target/registry ' + [guid]::NewGuid().ToString('N').Substring(0,12))
$registry = Join-Path $root 'offline store'
$app = Join-Path $root 'consumer'
$exact = Join-Path $root 'exact consumer'
$source = Join-Path $root 'package source'
New-Item -ItemType Directory -Path $app,$exact,(Join-Path $source 'lib') | Out-Null

function Invoke-Azra([string]$Dir,[string[]]$Arguments) {
    Push-Location -LiteralPath $Dir
    try {
        $out = & $Compiler @Arguments
        [pscustomobject]@{Exit=$LASTEXITCODE; Text=($out -join ([string][char]10)).Trim()}
    } finally { Pop-Location }
}
function Need([bool]$OK,[string]$Label,$Outcome) {
    if (-not $OK) { throw "$Label failed (exit $($Outcome.Exit)): $($Outcome.Text)" }
    "PASS $Label"
}
function Source-Version([string]$Version,[int]$Number) {
    [IO.File]::WriteAllLines((Join-Path $source 'azra.toml'), @('[package]','name = "arithmetic"',('version = "' + $Version + '"'),'entry = "lib/math.vibe"'))
    [IO.File]::WriteAllLines((Join-Path $source 'lib/math.vibe'), @('use "helper.vibe"','define answer:','    give back helper with'))
    [IO.File]::WriteAllLines((Join-Path $source 'lib/helper.vibe'), @('define helper:',("    give back $Number")))
    [IO.File]::WriteAllText((Join-Path $source 'NOT_PART_OF_PACKAGE.txt'),'not package source')
}
function Init-App([string]$Dir) {
    $init = Invoke-Azra $Dir @('init','consumer')
    if ($init.Exit -ne 0) { throw "Could not initialize fixture: $($init.Text)" }
    [IO.File]::WriteAllLines((Join-Path $Dir 'main.vibe'), @('use "arithmetic"','say answer with'))
}

$priorPath = $env:PATH
$priorRegistry = $env:AZRA_REGISTRY
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:AZRA_REGISTRY = $registry
    Source-Version '1.2.0' 12
    $r = Invoke-Azra $app @('pkg','publish',$source)
    Need ($r.Exit -eq 0 -and $r.Text.Contains('published offline: arithmetic@1.2.0') -and (Test-Path -LiteralPath (Join-Path $registry 'arithmetic/1.2.0/lib/helper.vibe')) -and -not (Test-Path -LiteralPath (Join-Path $registry 'arithmetic/1.2.0/NOT_PART_OF_PACKAGE.txt'))) 'publish only manifest and source modules into a version snapshot' $r

    Source-Version '1.2.0' 99
    $r = Invoke-Azra $app @('pkg','publish',$source)
    Need ($r.Exit -ne 0 -and $r.Text.Contains('immutable offline version already exists') -and [IO.File]::ReadAllText((Join-Path $registry 'arithmetic/1.2.0/lib/helper.vibe')).Contains('back 12')) 'refuse to replace an existing version' $r

    Init-App $app
    $r = Invoke-Azra $app @('pkg','add','arithmetic@^1.2.0')
    Need ($r.Exit -eq 0 -and [IO.File]::ReadAllText((Join-Path $app 'azra.toml')).Contains('arithmetic = "^1.2.0"')) 'add a registry version requirement' $r
    $r = Invoke-Azra $app @('run','main.vibe')
    Need ($r.Exit -ne 0 -and $r.Text.Contains('not locked')) 'do not silently select an uninstalled registry version' $r
    $r = Invoke-Azra $app @('pkg','install')
    $lockFile = Join-Path $app 'azra.lock'
    $lock = [IO.File]::ReadAllText($lockFile)
    Need ($r.Exit -eq 0 -and $lock.Contains('version = "1.2.0"') -and $lock.Contains('source = "native-registry"')) 'record the selected immutable version' $r
    $r = Invoke-Azra $app @('run','main.vibe')
    Need ($r.Exit -eq 0 -and $r.Text -ceq '12') 'run from snapshot, not edited publisher source' $r

    Source-Version '1.10.0' 110
    $r = Invoke-Azra $app @('pkg','publish',$source)
    Need ($r.Exit -eq 0) 'publish a compatible newer version' $r
    Source-Version '2.0.0' 200
    $r = Invoke-Azra $app @('pkg','publish',$source)
    Need ($r.Exit -eq 0) 'publish an incompatible newer major version' $r
    $r = Invoke-Azra $app @('pkg','list')
    Need ($r.Exit -eq 0 -and $r.Text.Contains('arithmetic@1.2.0') -and $r.Text.Contains('arithmetic@1.10.0') -and $r.Text.Contains('arithmetic@2.0.0')) 'list the stored versions' $r
    $r = Invoke-Azra $app @('pkg','install')
    Need ($r.Exit -eq 0 -and [IO.File]::ReadAllText($lockFile) -ceq $lock) 'keep the compatible lock when another version is published' $r
    $r = Invoke-Azra $app @('run','main.vibe')
    Need ($r.Exit -eq 0 -and $r.Text -ceq '12') 'old project still runs the locked version' $r

    $r = Invoke-Azra $app @('pkg','install','--update')
    Need ($r.Exit -eq 0 -and [IO.File]::ReadAllText($lockFile).Contains('version = "1.10.0"')) 'explicitly update to the newest compatible numeric version' $r
    $r = Invoke-Azra $app @('pkg','tree')
    Need ($r.Exit -eq 0 -and $r.Text.Contains('arithmetic@1.10.0')) 'tree reports the locked version' $r
    $r = Invoke-Azra $app @('build','main.vibe','--out','with-registry.exe')
    $standalone = & (Join-Path $app 'with-registry.exe')
    Need ($r.Exit -eq 0 -and $LASTEXITCODE -eq 0 -and ($standalone -join '').Trim() -ceq '110') 'standalone builds include code from the locked package' $r

    Init-App $exact
    $r = Invoke-Azra $exact @('pkg','add','arithmetic@1.2.0')
    Need ($r.Exit -eq 0) 'accept an exact version requirement' $r
    $r = Invoke-Azra $exact @('pkg','install')
    Need ($r.Exit -eq 0 -and [IO.File]::ReadAllText((Join-Path $exact 'azra.lock')).Contains('version = "1.2.0"')) 'exact version does not drift' $r
    $r = Invoke-Azra $exact @('pkg','add','missing@^1.0.0')
    Need ($r.Exit -eq 0) 'record a requirement before publication' $r
    $previous = [IO.File]::ReadAllText((Join-Path $exact 'azra.lock'))
    $r = Invoke-Azra $exact @('pkg','install')
    Need ($r.Exit -ne 0 -and $r.Text.Contains('no matching offline package: missing') -and [IO.File]::ReadAllText((Join-Path $exact 'azra.lock')) -ceq $previous) 'failed resolution leaves the existing lockfile intact' $r
    $r = Invoke-Azra $app @('pkg','add','wrong@1.02.0')
    Need ($r.Exit -ne 0 -and $r.Text.Contains('invalid registry version')) 'reject malformed stable versions' $r
    $lockBeforeRemoval = [IO.File]::ReadAllText($lockFile)
    $r = Invoke-Azra $app @('pkg','remove','arithmetic')
    $manifestAfterRemoval = [IO.File]::ReadAllText((Join-Path $app 'azra.toml'))
    Need ($r.Exit -eq 0 -and -not $manifestAfterRemoval.Contains('arithmetic =') -and [IO.File]::ReadAllText($lockFile) -ceq $lockBeforeRemoval) 'remove the registry requirement without rewriting the lock prematurely' $r
    $r = Invoke-Azra $app @('pkg','install')
    Need ($r.Exit -eq 0 -and -not [IO.File]::ReadAllText($lockFile).Contains('name = "arithmetic"') -and (Test-Path -LiteralPath (Join-Path $registry 'arithmetic/1.10.0/lib/math.vibe'))) 'refresh the lock and retain the immutable snapshot' $r
} finally {
    $env:PATH = $priorPath
    $env:AZRA_REGISTRY = $priorRegistry
}
"Native offline registry workflow passed: $root"
