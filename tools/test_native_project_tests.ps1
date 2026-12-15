param(
    [Parameter(Mandatory)][string]$Compiler,
    [switch]$ModuleOnly
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not [IO.Path]::IsPathRooted($Compiler)) { $Compiler = Join-Path $repo $Compiler }
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$stageRel = 'target/project-tests-' + [guid]::NewGuid().ToString('N')
$stage = Join-Path $repo $stageRel
New-Item -ItemType Directory -Path $stage | Out-Null
function Fixture($name, $body) {
    [IO.File]::WriteAllText((Join-Path $stage $name), ($body -replace "`r`n","`n"))
}
Fixture 'helper.vibe' @"
define double with n:
    give back n * 2
"@
Fixture 'pass.vibe' @'
use "helper.vibe"
say "setup marker"
test "first: reads setup":
    assert equals multiplier, 3

# A blank or unindented comment does not end a test.
    set value to double with multiplier
    assert equals value, 6
set multiplier to 3
test "second says \"hi\"":
    assert equals multiplier, 3
'@
Fixture 'crlf.vibe' 'use "crlf-helper.vibe"'
[IO.File]::WriteAllLines((Join-Path $stage 'crlf-helper.vibe'), @('test "arithmetic":', '    assert equals 6 * 7, 42'))
Fixture 'fail.vibe' @"
test "named failure":
    assert equals 3, 4
test "must not execute":
    say "unexpected continuation"
"@
Fixture 'none.vibe' 'say "unexpected setup without tests"'
Fixture 'bad-header.vibe' @"
test "missing colon"
    say "invalid body"
"@
Fixture 'bad-return.vibe' @"
test "return is invalid":
    give back 42
"@
Fixture 'bad-empty.vibe' @"
test "empty":
    # no code
"@
function Run-Project($name) {
    $info = [Diagnostics.ProcessStartInfo]::new($Compiler)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.WorkingDirectory = $repo
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    $path = "$stageRel/$name"
    if ($ModuleOnly) {
        $driver = @('$use$', ('set path to "' + $path + '"'), 'set input to read file path', 'run_project_tests with path, input') -join "`n"
        Fixture 'driver.vibe' ($driver.Replace('$use$', 'use "../../tools/project_tests.vibe"') + "`n")
        $info.ArgumentList.Add('run')
        $info.ArgumentList.Add("$stageRel/driver.vibe")
    } else {
        $info.ArgumentList.Add('test')
        $info.ArgumentList.Add($path)
    }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(45000)) {
            $proc.Kill($true)
            $proc.WaitForExit()
            throw "$name timed out after 45 seconds"
        }
        $out = $stdout.GetAwaiter().GetResult() -replace "`r`n","`n"
        $err = $stderr.GetAwaiter().GetResult() -replace "`r`n","`n"
        [pscustomobject]@{ Exit = $proc.ExitCode; Out = $out; Combined = "$out`n$err" }
    } finally { $proc.Dispose() }
}
function Require($label, $pass, $result) {
    if (-not $pass) { throw "$label failed (exit $($result.Exit)):`n$($result.Combined)" }
    Write-Output "PASS $label"
}
try {
    $r = Run-Project 'pass.vibe'
    $expected = @('setup marker','RUN first: reads setup','PASS first: reads setup','RUN second says "hi"','PASS second says "hi"','2 passed, 0 failed') -join "`n"
    Require 'tests execute in order after one setup pass' ($r.Exit -eq 0 -and $r.Out.Contains("$expected`n") -and ([regex]::Matches($r.Out, '(?m)^setup marker$').Count -eq 1)) $r

    $r = Run-Project 'crlf.vibe'
    Require 'Windows CRLF source and imported tests' ($r.Exit -eq 0 -and $r.Out.Contains('PASS arithmetic') -and $r.Out.Contains('1 passed, 0 failed')) $r

    $r = Run-Project 'fail.vibe'
    Require 'assertion failure names its test and stops later tests' ($r.Exit -gt 0 -and $r.Out.Contains("RUN named failure`n") -and $r.Combined.Contains('assertion failed:') -and -not $r.Combined.Contains('unexpected continuation') -and -not $r.Out.Contains('PASS named failure')) $r

    $r = Run-Project 'none.vibe'
    Require 'no tests found without running ordinary source' ($r.Exit -eq 0 -and $r.Out.Contains('no project test blocks found') -and -not $r.Out.Contains('unexpected setup without tests')) $r

    foreach ($case in @(@('bad-header.vibe','expected a test header'), @('bad-return.vibe','give back is not allowed'), @('bad-empty.vibe','project test has no body'))) {
        $r = Run-Project $case[0]
        Require "reject $($case[0])" ($r.Exit -gt 0 -and $r.Combined.Contains($case[1])) $r
    }
    if (-not $ModuleOnly) {
        $r = Run-Project 'missing.vibe'
        Require 'reject missing project file' ($r.Exit -gt 0 -and $r.Combined.Contains('source file not found')) $r
    }
} finally {
    Write-Output "Project test smoke fixtures: $stage"
}
