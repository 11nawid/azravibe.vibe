param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Split-Path -Parent $PSScriptRoot
$stage = Join-Path $root ('target/native CLI smoke ' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null

function Invoke-Smoke([string]$Exe, [string[]]$Arguments) {
    $info = [Diagnostics.ProcessStartInfo]::new($Exe)
    $info.WorkingDirectory = $stage
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.UTF8Encoding]::new()
    $info.StandardErrorEncoding = [Text.UTF8Encoding]::new()
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(15000)) {
            $proc.Kill($true)
            $proc.WaitForExit()
            throw "Timed out: $Exe $($Arguments -join ' ')"
        }
        [pscustomobject]@{ Exit = $proc.ExitCode; Text = ($stdout.GetAwaiter().GetResult() + $stderr.GetAwaiter().GetResult()).TrimEnd() }
    } finally { $proc.Dispose() }
}
function Assert-Smoke([bool]$Against, [string]$Message) {
    if (-not $Against) { throw $Message }
    "PASS $Message"
}
$version = Invoke-Smoke $Compiler @('--version')
Assert-Smoke ($version.Exit -eq 0 -and $version.Text -match '^Azravibe \S+ \(native Windows x64 preview\)$') 'native version'
$eval = Invoke-Smoke $Compiler @('eval','say "hello from eval"')
Assert-Smoke ($eval.Exit -eq 0 -and $eval.Text -ceq 'hello from eval') 'quoted eval'
$zeroArgs = Invoke-Smoke $Compiler @('eval', ("define answer:`n    give back 42`nsay answer with"))
Assert-Smoke ($zeroArgs.Exit -eq 0 -and $zeroArgs.Text -ceq '42') 'zero-argument function'
$wrongArity = Invoke-Smoke $Compiler @('eval', ("define answer with n:`n    give back n`nsay answer with"))
Assert-Smoke ($wrongArity.Exit -ne 0 -and $wrongArity.Text -like '*wrong number of arguments*') 'missing function argument rejected'
$bad = Invoke-Smoke $Compiler @('not-a-command')
Assert-Smoke ($bad.Exit -eq 1 -and $bad.Text -like '*unknown command*') 'unknown command rejected'
$file = Join-Path $stage 'source with spaces.vibe'
$out = Join-Path $stage 'output with spaces.exe'
$lf = [string][char]10
$raw = @('if true:  ',([string][char]9+'say "inside"   '),'say "outside"   ','','') -join $lf
$expected = @('if true:','    say "inside"','say "outside"','') -join $lf
[IO.File]::WriteAllText($file,$raw)
$check = Invoke-Smoke $Compiler @('fmt','--check',$file)
Assert-Smoke ($check.Exit -eq 1 -and [IO.File]::ReadAllText($file) -ceq $raw) 'fmt --check does not write'
$format = Invoke-Smoke $Compiler @('fmt',$file)
Assert-Smoke ($format.Exit -eq 0 -and [IO.File]::ReadAllText($file) -ceq $expected) 'fmt preserves block structure'
$again = Invoke-Smoke $Compiler @('fmt',$file,'--check')
Assert-Smoke ($again.Exit -eq 0 -and [IO.File]::ReadAllText($file) -ceq $expected) 'formatter is idempotent'
$run = Invoke-Smoke $Compiler @('run',$file)
Assert-Smoke ($run.Exit -eq 0 -and ($run.Text -replace '\r\n', $lf) -ceq ('inside'+$lf+'outside')) 'spaced source path and unchanged program output'
$badBuild = Invoke-Smoke $Compiler @('build',$file,'--out')
Assert-Smoke ($badBuild.Exit -eq 1 -and $badBuild.Text -like '*usage: azra build*') 'incomplete build option rejected'
$emit = Invoke-Smoke $Compiler @('build',$file,'--out',$out)
Assert-Smoke ($emit.Exit -eq 0 -and (Test-Path -LiteralPath $out -PathType Leaf)) 'spaced output path'
$program = Invoke-Smoke $out @()
Assert-Smoke ($program.Exit -eq 0 -and ($program.Text -replace '\s','') -ceq 'insideoutside') 'generated standalone executable'
$unicode = Join-Path $stage 'utf8.vibe'
$accent = [string][char]0x00e9
$face = [char]::ConvertFromUtf32(0x1f642)
$line = 'set phrase to "caf' + $accent + $face + '"'
[IO.File]::WriteAllText($unicode,(@($line,'say length of phrase','set pieces to split phrase by ""','say length of pieces','say item 4 of pieces','say item 5 of pieces') -join $lf)+$lf)
$utf = Invoke-Smoke $Compiler @('run',$unicode)
Assert-Smoke ($utf.Exit -eq 0 -and ($utf.Text -replace '\r\n',$lf) -ceq (@('5','5',$accent,$face) -join $lf)) 'UTF-8 length and split by characters'
"Native CLI smoke passed; outputs: $stage"
