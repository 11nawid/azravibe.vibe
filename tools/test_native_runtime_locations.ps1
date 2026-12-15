param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path (Split-Path -Parent $PSScriptRoot) ('target/runtime locations ' + [guid]::NewGuid().ToString('N').Substring(0,10))
New-Item -ItemType Directory -Path (Join-Path $root 'nested imports') | Out-Null
function Fixture([string]$Relative,[string[]]$Lines) {
    $path = Join-Path $root $Relative
    [IO.File]::WriteAllLines($path,$Lines,[Text.UTF8Encoding]::new($false))
    $path
}
function Invoke-Case([string[]]$Arguments) {
    $output = & $Compiler @Arguments
    [pscustomobject]@{Exit=$LASTEXITCODE; Text=($output -join ([string][char]10))}
}
function Need([bool]$OK,[string]$Label,$Outcome) {
    if (-not $OK) { throw "$Label failed (exit $($Outcome.Exit)): $($Outcome.Text)" }
    "PASS $Label"
}
function Has-Location($Result,[string]$Relative,[int]$Line,[string]$Message,[string]$Excerpt) {
    $expected = (Join-Path $root $Relative).Replace('\','/') + ':'+$Line+': runtime error: '+$Message
    return $Result.Exit -ne 0 -and $Result.Text.Replace('\','/').Contains($expected) -and $Result.Text.Contains('    '+$Excerpt)
}
$rootFile = Fixture 'main division.vibe' @('note: preserve line numbers','','set divisor to 0','say 42 / divisor')
$r = Invoke-Case @('run',$rootFile)
Need (Has-Location $r 'main division.vibe' 4 'division by zero' 'say 42 / divisor') 'main-file division by zero uses original source line' $r
$caller = Fixture 'imported call.vibe' @('use "nested imports/bridge"','say numerator with 21')
$null = Fixture 'nested imports/bridge.vibe' @('note: intermediary', 'use "fault"')
$null = Fixture 'nested imports/fault.vibe' @('note: source location belongs here','define numerator with n:','    set divisor to 0','    give back n / divisor')
$r = Invoke-Case @('run',$caller)
Need (Has-Location $r 'nested imports/fault.vibe' 4 'division by zero' '    give back n / divisor') 'nested imported function reports its own original source' $r
$callerAfterReturn = Fixture 'after function returns.vibe' @('define numerator:','    give back 21','say numerator / 0')
$r = Invoke-Case @('run',$callerAfterReturn)
Need (Has-Location $r 'after function returns.vibe' 3 'division by zero' 'say numerator / 0') 'restore the caller source after a function returns' $r
$whileFile = Fixture 'while condition.vibe' @('set divisor to 1','while 1 / divisor equals 1:','    set divisor to 0')
$r = Invoke-Case @('run',$whileFile)
Need (Has-Location $r 'while condition.vibe' 2 'division by zero' 'while 1 / divisor equals 1:') 'repeat loop condition restores the header location' $r
$elseFile = Fixture 'else if.vibe' @('if false:','    say "no"','otherwise if 1 / 0 equals 1:','    say "no"')
$r = Invoke-Case @('run',$elseFile)
Need (Has-Location $r 'else if.vibe' 3 'division by zero' 'otherwise if 1 / 0 equals 1:') 'otherwise-if condition reports its own header' $r
$test = Fixture 'assertion.vibe' @('note: keep this original line','','test "invariant":','    assert equals 2, 3')
$r = Invoke-Case @('test',$test)
Need ((Has-Location $r 'assertion.vibe' 4 'assertion failed:' '    assert equals 2, 3') -and $r.Text.Contains('RUN invariant')) 'assertion points to original line after test transformation' $r
$errorFile = Fixture 'explicit error.vibe' @('error "deliberate failure"')
$r = Invoke-Case @('run',$errorFile)
Need (Has-Location $r 'explicit error.vibe' 1 'deliberate failure' 'error "deliberate failure"') 'explicit runtime failures carry source text' $r
$explicitFail = Fixture 'fail statement.vibe' @('note: keep this line','say "before"','fail with "stop here"','say "after"')
$r = Invoke-Case @('run',$explicitFail)
Need ((Has-Location $r 'fail statement.vibe' 3 'stop here' 'fail with "stop here"') -and $r.Text.Contains('before') -and -not $r.Text.Contains('after')) 'fail with stops execution and reports its original line' $r
$badFail = Fixture 'bad fail statement.vibe' @('fail with')
$r = Invoke-Case @('check',$badFail)
Need ($r.Exit -gt 0 -and $r.Text -like '*bad fail statement.vibe:1: error: expected fail with MESSAGE*') 'check rejects a fail statement without a message' $r
$unknownCall = Fixture 'bad arity.vibe' @('define id with value:','    give back value','say id with')
$r = Invoke-Case @('run',$unknownCall)
Need (Has-Location $r 'bad arity.vibe' 3 'wrong number of arguments for id' 'say id with') 'call-site errors point to the caller' $r
$plain = Fixture 'plain.vibe' @('set x to 21','say x * 2')
$r = Invoke-Case @('run',$plain)
Need ($r.Exit -eq 0 -and $r.Text -ceq '42') 'normal program output is unchanged' $r
"Native runtime source locations passed: $root"
