param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Split-Path -Parent $PSScriptRoot
$stage = Join-Path $root ('target/native CLI smoke ' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null

function Invoke-Smoke([string]$Exe, [string[]]$Arguments, [string]$InputText) {
    $info = [Diagnostics.ProcessStartInfo]::new($Exe)
    $info.WorkingDirectory = $stage
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $hasInput = $PSBoundParameters.ContainsKey("InputText")
    $info.RedirectStandardInput = $hasInput
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.UTF8Encoding]::new()
    $info.StandardErrorEncoding = [Text.UTF8Encoding]::new()
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if ($hasInput) {
            $proc.StandardInput.Write($InputText)
            $proc.StandardInput.Close()
        }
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
$shortVersion = Invoke-Smoke $Compiler @('-v')
Assert-Smoke ($shortVersion.Exit -eq 0 -and $shortVersion.Text -ceq $version.Text) 'short version flag matches --version'
$eval = Invoke-Smoke $Compiler @('eval','say "hello from eval"')
Assert-Smoke ($eval.Exit -eq 0 -and $eval.Text -ceq 'hello from eval') 'quoted eval'
$evalParts = Invoke-Smoke $Compiler @('eval','say','40','+','2')
Assert-Smoke ($evalParts.Exit -eq 0 -and $evalParts.Text -ceq '42') 'eval accepts source split over arguments'
$emptyEval = Invoke-Smoke $Compiler @('eval',' ')
Assert-Smoke ($emptyEval.Exit -ne 0 -and $emptyEval.Text -like '*usage: azra eval*') 'eval rejects blank source'
$zeroArgs = Invoke-Smoke $Compiler @('eval', ("define answer:`n    give back 42`nsay answer with"))
Assert-Smoke ($zeroArgs.Exit -eq 0 -and $zeroArgs.Text -ceq '42') 'zero-argument function'
$wrongArity = Invoke-Smoke $Compiler @('eval', ("define answer with n:`n    give back n`nsay answer with"))
Assert-Smoke ($wrongArity.Exit -ne 0 -and $wrongArity.Text -like '*wrong number of arguments*') 'missing function argument rejected'
$bad = Invoke-Smoke $Compiler @('not-a-command')
Assert-Smoke ($bad.Exit -eq 1 -and $bad.Text -like '*unknown command*') 'unknown command rejected'
$inputProbe = Join-Path $stage 'input probe.vibe'
$inputApp = Join-Path $stage 'input probe.exe'
[IO.File]::WriteAllLines($inputProbe, @(
    'say "Enter something:"',
    'set first to read line',
    'set second to read line',
    'set last to read line',
    'say "[" + first + "]"',
    'say "[" + second + "]"',
    'say last equals null'
))
$inputExpected = "Enter something:`n[hello]`n[]`ntrue"
$inputRun = Invoke-Smoke $Compiler @('run',$inputProbe) -InputText "hello`r`n`r`n"
Assert-Smoke ($inputRun.Exit -eq 0 -and ($inputRun.Text -replace '
',"`n") -ceq $inputExpected) 'read line distinguishes text, an empty line, and EOF'
$inputBuild = Invoke-Smoke $Compiler @('build',$inputProbe,'--out',$inputApp)
Assert-Smoke ($inputBuild.Exit -eq 0 -and (Test-Path -LiteralPath $inputApp -PathType Leaf)) 'read line selects the packaged runtime'
$inputPortable = Invoke-Smoke $inputApp @() -InputText "hello`r`n`r`n"
Assert-Smoke ($inputPortable.Exit -eq 0 -and ($inputPortable.Text -replace '
',"`n") -ceq $inputExpected) 'standalone app reads standard input'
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
$direct = Invoke-Smoke $Compiler @($file)
Assert-Smoke ($direct.Exit -eq 0 -and $direct.Text -ceq $run.Text) 'direct invocation matches run for a source path with spaces'
$eventFile = Join-Path $stage 'mixed case event.VIBE'
[IO.File]::WriteAllText($eventFile, @('say "loaded"','when start:','    say "started"','when key space:','    say "pressed"') -join $lf)
$directEvent = Invoke-Smoke $Compiler @($eventFile,'--trigger=key space')
$explicitEvent = Invoke-Smoke $Compiler @('run',$eventFile,'--trigger=key space')
Assert-Smoke ($directEvent.Exit -eq 0 -and $explicitEvent.Exit -eq 0 -and
    $directEvent.Text -ceq $explicitEvent.Text -and $directEvent.Text -like '*pressed*') 'direct mixed-case source invocation preserves event flags'
$noDirect = Invoke-Smoke $Compiler @('missing.vibe')
Assert-Smoke ($noDirect.Exit -ne 0 -and $noDirect.Text -like '*source file not found*') 'a missing direct source gets a file diagnostic'
$badDirect = Invoke-Smoke $Compiler @($file,'--not-a-run-option')
Assert-Smoke ($badDirect.Exit -ne 0 -and $badDirect.Text -like '*unsupported run option*' -and $badDirect.Text -notlike '*inside*') 'direct invocation validates options before running'
$vmBefore = Invoke-Smoke $Compiler @('run','--vm',$file)
$vmAfter = Invoke-Smoke $Compiler @('run',$file,'--vm')
Assert-Smoke ($vmBefore.Exit -eq 0 -and $vmAfter.Exit -eq 0 -and $vmBefore.Text -ceq $run.Text -and $vmAfter.Text -ceq $run.Text) 'legacy run --vm flag works in either order'
$badRun = Invoke-Smoke $Compiler @('run',$file,'--not-a-run-option')
Assert-Smoke ($badRun.Exit -ne 0 -and $badRun.Text -like '*unsupported run option*' -and $badRun.Text -notlike '*inside*') 'unsupported run flags fail before execution'
$badBuild = Invoke-Smoke $Compiler @('build',$file,'--out')
Assert-Smoke ($badBuild.Exit -eq 1 -and $badBuild.Text -like '*usage: azra build*') 'incomplete build option rejected'
$emit = Invoke-Smoke $Compiler @('build',$file,'--out',$out)
Assert-Smoke ($emit.Exit -eq 0 -and (Test-Path -LiteralPath $out -PathType Leaf)) 'spaced output path'
$program = Invoke-Smoke $out @()
Assert-Smoke ($program.Exit -eq 0 -and ($program.Text -replace '\s','') -ceq 'insideoutside') 'generated standalone executable'
$defaultOut = Join-Path $stage 'source with spaces.exe'
$named = Invoke-Smoke $Compiler @('build','--name','Display label',$file)
Assert-Smoke ($named.Exit -eq 0 -and (Test-Path -LiteralPath $defaultOut -PathType Leaf)) 'build accepts legacy --name before source and defaults to source stem'
$multiDot = Join-Path $stage 'lib.tools.vibe'
[IO.File]::WriteAllText($multiDot,'say 7')
$multi = Invoke-Smoke $Compiler @('build',$multiDot)
Assert-Smoke ($multi.Exit -eq 0 -and (Test-Path -LiteralPath (Join-Path $stage 'lib.tools.exe') -PathType Leaf)) 'default output removes only the final extension'
$nestedOut = Join-Path $stage 'new dir/deeper/with name.exe'
$namedNested = Invoke-Smoke $Compiler @('build','--out',$nestedOut,$file,'--name','Display label')
Assert-Smoke ($namedNested.Exit -eq 0 -and (Test-Path -LiteralPath $nestedOut -PathType Leaf)) 'explicit output wins and creates missing parent directories'
$nestedRun = Invoke-Smoke $nestedOut @()
Assert-Smoke ($nestedRun.Exit -eq 0 -and ($nestedRun.Text -replace '\s','') -ceq 'insideoutside') 'nested standalone executable runs'
$missingName = Invoke-Smoke $Compiler @('build',$file,'--name','--out',$out)
Assert-Smoke ($missingName.Exit -ne 0 -and $missingName.Text -like '*missing value for --name*') 'build rejects a missing --name value before another flag'
$extraInput = Invoke-Smoke $Compiler @('build',$file,$multiDot)
Assert-Smoke ($extraInput.Exit -ne 0 -and $extraInput.Text -like '*unexpected build argument*') 'build rejects a second source'
$badParent = Join-Path $stage 'not a directory'
[IO.File]::WriteAllText($badParent,'keep')
$blockedOut = Join-Path $badParent 'app.exe'
$blocked = Invoke-Smoke $Compiler @('build',$file,'--out',$blockedOut)
Assert-Smoke ($blocked.Exit -ne 0 -and [IO.File]::ReadAllText($badParent) -ceq 'keep') 'build does not replace a file that blocks the output directory'
$unicode = Join-Path $stage 'utf8.vibe'
$accent = [string][char]0x00e9
$face = [char]::ConvertFromUtf32(0x1f642)
$line = 'set phrase to "caf' + $accent + $face + '"'
[IO.File]::WriteAllText($unicode,(@($line,'say length of phrase','set pieces to split phrase by ""','say length of pieces','say item 4 of pieces','say item 5 of pieces') -join $lf)+$lf)
$utf = Invoke-Smoke $Compiler @('run',$unicode)
Assert-Smoke ($utf.Exit -eq 0 -and ($utf.Text -replace '\r\n',$lf) -ceq (@('5','5',$accent,$face) -join $lf)) 'UTF-8 length and split by characters'
"Native CLI smoke passed; outputs: $stage"
