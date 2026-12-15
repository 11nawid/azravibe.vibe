param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$suite = Join-Path (Split-Path -Parent $PSScriptRoot) ('target/diagnostics ' + [guid]::NewGuid().ToString('N').Substring(0,12))
$moduleDir = Join-Path $suite 'nested modules'
New-Item -ItemType Directory -Path $moduleDir | Out-Null
function Fixture([string]$Relative,[string[]]$Lines) {
    $file = Join-Path $suite $Relative
    [IO.File]::WriteAllLines($file,$Lines,[Text.UTF8Encoding]::new($false))
    $file
}
function Run-Diagnostic([string[]]$Arguments) {
    $out = & $Compiler @Arguments
    [pscustomobject]@{ Exit=$LASTEXITCODE; Text=($out -join ([string][char]10)) }
}
function Need([bool]$OK,[string]$Label,$Result) {
    if (-not $OK) { throw "$Label failed (exit $($Result.Exit)): $($Result.Text)" }
    "PASS $Label"
}
function Expect-At($Result,[string]$Relative,[int]$Line,[string]$Message,[string]$Excerpt) {
    $start = (Join-Path $suite $Relative).Replace('\','/') + ":${Line}: error: $Message"
    $haystack = $Result.Text.Replace('\','/')
    return ($Result.Exit -ne 0 -and $haystack.Contains($start) -and $Result.Text.Contains('    '+$Excerpt))
}
$invalid = Fixture 'main invalid.vibe' @('note: blank lines still count', '', 'say "before"', 'set value to')
$r = Run-Diagnostic @('check',$invalid)
Need (Expect-At $r 'main invalid.vibe' 4 'expected a value after to in assignment' 'set value to') 'check reports the original line and excerpt' $r
$r = Run-Diagnostic @('run',$invalid)
Need ((Expect-At $r 'main invalid.vibe' 4 'expected a value after to in assignment' 'set value to') -and -not $r.Text.Contains('before')) 'run validates before executing a statement' $r
$output = Join-Path $suite 'not-built.exe'
$r = Run-Diagnostic @('build',$invalid,'--out',$output)
Need ((Expect-At $r 'main invalid.vibe' 4 'expected a value after to in assignment' 'set value to') -and -not (Test-Path -LiteralPath $output)) 'build fails with the same location and emits no binary' $r

$entry = Fixture 'imports.vibe' @('note: root file','use "nested modules/bridge"','say "parent"')
$null = Fixture 'nested modules/bridge.vibe' @('note: intermediate module','use "bad child"')
$null = Fixture 'nested modules/bad child.vibe' @('','note: quoted string is malformed','say "missing quote')
$r = Run-Diagnostic @('check',$entry)
Need (Expect-At $r 'nested modules/bad child.vibe' 3 'unterminated string' 'say "missing quote') 'points across two imports to the original child file' $r

$missing = Fixture 'missing.vibe' @('note: first', '', 'use "file that does not exist"')
$r = Run-Diagnostic @('check',$missing)
Need (Expect-At $r 'missing.vibe' 3 'module not found: file that does not exist.vibe' 'use "file that does not exist"') 'missing imports point to the directive' $r
$badImport = Fixture 'bad import.vibe' @('use unquoted')
$r = Run-Diagnostic @('check',$badImport)
Need (Expect-At $r 'bad import.vibe' 1 'expected a quoted module path after use' 'use unquoted') 'rejects a malformed module directive' $r
$badColon = Fixture 'bad colon.vibe' @('if true','    say "yes"')
$r = Run-Diagnostic @('check',$badColon)
Need (Expect-At $r 'bad colon.vibe' 1 'expected a colon at the end of the block header' 'if true') 'points to a block header missing its colon' $r
$emptyBlock = Fixture 'empty block.vibe' @('if true:', '    # this is not an executable body', 'say "done"')
$r = Run-Diagnostic @('check',$emptyBlock)
Need (Expect-At $r 'empty block.vibe' 1 'expected an indented block after this line' 'if true:') 'points to the header of a missing body' $r
$badSay = Fixture 'bad say.vibe' @('note: no expression supplied','say')
$r = Run-Diagnostic @('check',$badSay)
Need (Expect-At $r 'bad say.vibe' 2 'expected a value after say' 'say') 'rejects a bare say instead of generating bad code' $r
$testFile = Fixture 'bad test.vibe' @('test "one":','    set x to')
$r = Run-Diagnostic @('test',$testFile)
Need (Expect-At $r 'bad test.vibe' 2 'expected a value after to in assignment' '    set x to') 'project tests validate original source before transforming blocks' $r

$valid = Fixture 'valid.vibe' @('note: comments can contain an unmatched "', 'if true:', '    say "A colon: and a # marker"')
$r = Run-Diagnostic @('run',$valid)
Need ($r.Exit -eq 0 -and $r.Text -ceq 'A colon: and a # marker') 'valid quotes and comments still run' $r
"Native source diagnostics passed: $suite"
