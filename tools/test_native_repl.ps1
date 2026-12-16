param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path

function Start-Repl([switch]$NoCommand) {
    $info = [Diagnostics.ProcessStartInfo]::new($Compiler)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardInputEncoding = [Text.UTF8Encoding]::new($false)
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    if (-not $NoCommand) { $info.ArgumentList.Add('repl') }
    [Diagnostics.Process]::Start($info)
}

function Receive-Repl($Process,[string]$Prefix='') {
    $stdout = $Process.StandardOutput.ReadToEndAsync()
    $stderr = $Process.StandardError.ReadToEndAsync()
    if (-not $Process.WaitForExit(60000)) { throw 'The REPL did not exit in time.' }
    $text = ($Prefix + $stdout.GetAwaiter().GetResult()) -replace '\r\n', [string][char]10
    if ($Process.ExitCode -ne 0) { throw "REPL exit $($Process.ExitCode): $text $($stderr.GetAwaiter().GetResult())" }
    $text
}

function Run-Transcript([string]$InputText,[switch]$WaitForPrompt,[switch]$NoCommand) {
    $p = Start-Repl -NoCommand:$NoCommand
    try {
        $prefix = ''
        if ($WaitForPrompt) {
            $reader = $p.StandardOutput
            for ($i = 0; $i -lt 200 -and -not $prefix.EndsWith('azra> '); $i++) {
                $char = [char[]]::new(1)
                $pending = $reader.ReadAsync($char,0,1)
                if (-not $pending.Wait(20000) -or $pending.Result -eq 0) {
                    throw 'The first prompt was not available before input.'
                }
                $prefix += $char[0]
            }
            if (-not $prefix.EndsWith('azra> ')) { throw "Missing first prompt: $prefix" }
            $p.Refresh()
            if ($p.PrivateMemorySize64 -gt 256MB) {
                throw "The idle REPL committed $([math]::Round($p.PrivateMemorySize64 / 1MB)) MiB before any input."
            }
        }
        $p.StandardInput.Write($InputText)
        $p.StandardInput.Close()
        Receive-Repl $p $prefix
    } finally {
        if (-not $p.HasExited) { $p.Kill($true) }
        $p.Dispose()
    }
}

function Need([bool]$OK,[string]$Label,[string]$Output) {
    if (-not $OK) { throw "$Label failed: $Output" }
    "PASS $Label"
}

$lines = @(
    'say "one-time effect"',
    'set answer to 40',
    'set answer to answer + 2',
    'say answer',
    'define double with number:',
    '    give back number * 2',
    '',
    'say double with 23',
    'define broken:',
    '    error "intentional"',
    '',
    'broken with',
    'say answer',
    'say double with',
    'say 1 / 0',
    'set unfinished to',
    'say 15',
    ':vars',
    'if true:',
    '    say "discarded text"',
    ':cancel',
    ':reset',
    ':vars',
    'say double with 4',
    ':help',
    ':quit',
    'say "should not run"'
)
$lf = [string][char]10
$scriptInput = ($lines -join ([string][char]13 + $lf)) + ([string][char]13 + $lf)
$transcript = Run-Transcript $scriptInput -WaitForPrompt
Need ($transcript.Contains('azra> ')) 'prompt appears before reading input' $transcript
Need (([regex]::Matches($transcript, 'one-time effect')).Count -eq 1) 'does not replay previous output' $transcript
Need (([regex]::Matches($transcript, '(?m)azra> 42$')).Count -eq 2) 'keeps variables across entries and function errors' $transcript
Need ($transcript.Contains('... ') -and $transcript -match '(?m)azra> 46$') 'retains a multi-line function in later entries' $transcript
Need ($transcript.Contains('error: intentional') -and $transcript.Contains('wrong number of arguments for double') -and $transcript.Contains('division by zero') -and $transcript.Contains('expected a value after to in assignment') -and $transcript -match '(?m)azra> 15$') 'recovers from common errors' $transcript
Need ($transcript.Contains('answer = 42') -and $transcript.Contains('no variables') -and $transcript.Contains('unknown builtin: double')) 'lists bindings and resets variables and functions' $transcript
Need (-not $transcript.Contains('discarded text') -and -not $transcript.Contains('should not run') -and $transcript.Contains(':help, :vars')) 'cancel help and quit commands' $transcript
$bare = Run-Transcript 'say 123' -NoCommand
Need ($bare.Contains('azra> 123')) 'no command opens a working REPL' $bare
$eof = Run-Transcript 'say "EOF line"'
Need ($eof.Contains('EOF line')) 'executes a final line without a newline before EOF' $eof
$oversize = Run-Transcript (('x' * 8200) + $lf + 'say 99' + $lf)
Need ($oversize.Contains('input line was too long') -and $oversize -match '(?m)azra> 99$') 'oversize line is discarded without ending the session' $oversize
