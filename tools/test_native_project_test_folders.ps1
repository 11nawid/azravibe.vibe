param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe test directories ' + [guid]::NewGuid().ToString('N'))
$suite = Join-Path $root 'suite with spaces'
$nested = Join-Path $suite '02 nested'
$good = Join-Path $root 'all good'
$empty = Join-Path $root 'empty'
New-Item -ItemType Directory -Path $nested,$good,$empty | Out-Null
function Fixture($Dir,$Name,[string[]]$Lines) {
    [IO.File]::WriteAllLines((Join-Path $Dir $Name),$Lines,[Text.UTF8Encoding]::new($false))
}
Fixture $suite '01 pass.vibe' @('test "first pass":', '    assert equals 3, 3')
Fixture $nested 'middle pass.VIBE' @('test "nested pass":', '    assert equals 7, 7')
Fixture $suite '03 assertion fails.vibe' @('test "intentional assertion":', '    assert equals 2, 3')
Fixture $suite '04 malformed.vibe' @('test "malformed header"', '    say "should not run"')
Fixture $suite '05 missing import.vibe' @('use "missing fixture"', 'test "never loaded":','    assert equals 3, 3')
Fixture $suite '06 last pass.vibe' @('test "last pass":', '    assert equals 42, 42')
Fixture $suite 'ignore me.vibe' @('use "unavailable helper"', 'say "unexpected non-test execution"')
Fixture $suite 'ignore.txt' @('test "unexpected text execution":','    assert equals 1, 2')
Fixture $good 'only test.vibe' @('test "all good":', '    assert equals 42, 42')

$default = Join-Path $root "default project"
$defaultTests = Join-Path $default 'tests'
New-Item -ItemType Directory -Path $defaultTests | Out-Null
Fixture $defaultTests 'default.vibe' @('test "default discovery":', '    assert equals 3, 3')

function Run-Tests($Argument, [string]$WorkingDirectory = $root) {
    $info = [Diagnostics.ProcessStartInfo]::new($Compiler)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $info.ArgumentList.Add('test')
    $info.WorkingDirectory = $WorkingDirectory
    if ($null -ne $Argument) { $info.ArgumentList.Add($Argument) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(60000)) { $proc.Kill($true); throw 'Directory runner timed out.' }
        $out = $stdout.GetAwaiter().GetResult() + $stderr.GetAwaiter().GetResult()
        [pscustomobject]@{ Exit=$proc.ExitCode; Text=($out -replace '\r\n', [string][char]10) }
    } finally { $proc.Dispose() }
}
function Need([bool]$OK,[string]$Label,$Outcome) {
    if (-not $OK) { throw "$Label failed (exit $($Outcome.Exit)): $($Outcome.Text)" }
    "PASS $Label"
}
$failed = Run-Tests $suite
Need ($failed.Exit -eq 1 -and $failed.Text.Contains('test files: 3 passed, 3 failed, 0 discovery errors')) 'summarize mixed outcomes and return a failure code' $failed
Need ($failed.Text.Contains('PASS first pass') -and $failed.Text.Contains('PASS nested pass') -and $failed.Text.Contains('PASS last pass')) 'discover nested tests and continue after failures' $failed
Need ($failed.Text.Contains('RUN intentional assertion') -and $failed.Text.Contains('assertion failed:') -and $failed.Text.Contains('expected a test header') -and $failed.Text.Contains('module not found')) 'preserve diagnostics from assertion, syntax and import failures' $failed
$names = @('01 pass.vibe','middle pass.VIBE','03 assertion fails.vibe','04 malformed.vibe','05 missing import.vibe','06 last pass.vibe')
$last = -1
foreach ($name in $names) {
    $next = $failed.Text.IndexOf($name,[StringComparison]::Ordinal)
    Need ($next -gt $last) "stable ordering: $name" $failed
    $last = $next
}
Need (-not $failed.Text.Contains('ignore me.vibe') -and -not $failed.Text.Contains('ignore.txt') -and -not $failed.Text.Contains('unexpected')) 'skip non-test source and non-Azravibe files' $failed
$passed = Run-Tests $good
Need ($passed.Exit -eq 0 -and $passed.Text.Contains('test files: 1 passed, 0 failed, 0 discovery errors')) 'return success when every file passes' $passed
$none = Run-Tests $empty
Need ($none.Exit -eq 0 -and $none.Text.Contains('no .vibe test files found under')) 'report an empty directory without failing' $none
$one = Run-Tests (Join-Path $good 'only test.vibe')
Need ($one.Exit -eq 0 -and $one.Text.Contains('1 passed, 0 failed') -and -not $one.Text.Contains('test files:')) 'preserve single-file behavior' $one
$auto = Run-Tests $null $default
Need ($auto.Exit -eq 0 -and $auto.Text.Contains('PASS default discovery')) 'test without a path discovers project tests' $auto
$absent = Run-Tests $null $empty
Need ($absent.Exit -ne 0 -and $absent.Text.Contains('no such test directory: tests')) 'reports a missing default test folder' $absent
"Native directory test smoke passed: $root"
