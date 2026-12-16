param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
$repo = Split-Path -Parent $PSScriptRoot
$stage = Join-Path $repo ('target/gui text smoke ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$source = Join-Path $stage 'counter test.vibe'
$out = Join-Path $stage 'counter test.exe'
$original = [IO.File]::ReadAllText((Join-Path $repo 'examples/native_counter.vibe')).Replace("`r`n","`n")
$original = $original.Replace('set running to 1',"set probe_timer to gui_timer with 55, 250`nset running to 1")
$probe = @"
    if ev equals 4:
        set first_text to get_text with title_lbl
        say first_text
        set ignored_result to set_text with title_lbl, "Counter working"
        set changed_text to get_text with title_lbl
        say changed_text
        set ignored_result to close_window with
        set running to 0
"@
$original = $original.Replace('    if ev equals 3:', ($probe.TrimEnd() + "`n" + '    if ev equals 3:'))
[IO.File]::WriteAllText($source,$original)
$idBefore = [Environment]::GetEnvironmentVariable('Path','User')
Push-Location $repo
try {
    & $compilerPath build $source --out $out
    if ($LASTEXITCODE -ne 0) { throw 'Could not build the GUI fixture.' }
} finally { Pop-Location }

$info = [Diagnostics.ProcessStartInfo]::new($out)
$info.WorkingDirectory = $stage
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.Environment['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
$proc = [Diagnostics.Process]::Start($info)
try {
    $stdout = $proc.StandardOutput.ReadToEndAsync()
    $stderr = $proc.StandardError.ReadToEndAsync()
    if (-not $proc.WaitForExit(8000)) {
        $proc.Kill()
        $proc.WaitForExit()
        throw 'The Windows GUI timer did not close the test app.'
    }
    $result = $stdout.GetAwaiter().GetResult().TrimEnd() -replace '\r\n', "`n"
    $errors = $stderr.GetAwaiter().GetResult()
    if ($proc.ExitCode -ne 0 -or $result -cne "Counter: 0`nCounter working") {
        throw "GUI counter text check failed: exit=$($proc.ExitCode); output=$result; errors=$errors"
    }
    if ([Environment]::GetEnvironmentVariable('Path','User') -cne $idBefore) {
        throw 'User PATH unexpectedly changed.'
    }
    'PASS native counter reads and changes GUI text after a window timer'
} finally { $proc.Dispose() }
