param([Parameter(Mandatory)][string]$Compiler, [switch]$TestWriteOnDisposableRunner)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if ($TestWriteOnDisposableRunner -and ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted')) {
    throw 'Registry write tests are restricted to disposable GitHub-hosted Windows runners.'
}
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
$stage = Join-Path (Split-Path -Parent $PSScriptRoot) ('target/setup path smoke ' + [Guid]::NewGuid().ToString('N'))
$bin = Join-Path $stage ('unicode ' + [char]0x65E5 + [char]0x672C)
[IO.Directory]::CreateDirectory($bin) | Out-Null
$exe = Join-Path $bin 'azra.exe'
Copy-Item -LiteralPath $compilerPath -Destination $exe
function Get-UserPath {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    if ($null -eq $key) { throw 'Missing Windows user Environment registry key' }
    try {
        if ($key.GetValueNames() -notcontains 'Path') { return @{ Exists=$false } }
        @{ Exists=$true; Value=$key.GetValue('Path',$null,'DoNotExpandEnvironmentNames'); Kind=$key.GetValueKind('Path') }
    } finally { $key.Dispose() }
}
function Set-UserPath($Snapshot) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment',$true)
    try {
        if ($Snapshot.Exists) { $key.SetValue('Path',$Snapshot.Value,$Snapshot.Kind) }
        else { $key.DeleteValue('Path',$false) }
    } finally { $key.Dispose() }
}
function Same-UserPath($A,$B) {
    $A.Exists -eq $B.Exists -and (!$A.Exists -or (
        $A.Kind -eq $B.Kind -and (($A.Value | ConvertTo-Json -Compress) -ceq ($B.Value | ConvertTo-Json -Compress))
    ))
}
$before = Get-UserPath
$session = $env:Path
$dry = & $exe setup-path --dry-run
if ($LASTEXITCODE -ne 0 -or ($dry -join ' ') -notmatch 'Would add to your Windows user PATH:') {
    throw "Dry-run failed: $dry"
}
$bad = & $exe setup-path --unknown
if ($LASTEXITCODE -eq 0 -or ($bad -join ' ') -notlike '*usage:*') { throw "Unknown option was not rejected: $bad" }
if (!(Same-UserPath $before (Get-UserPath)) -or $env:Path -cne $session) { throw 'Dry-run or invalid flags changed PATH' }
'PASS setup-path previews the Unicode compiler directory without changing user or session PATH'
$inputScript = Join-Path $stage 'portable.vibe'
$asciiOut = Join-Path $stage 'portable.exe'
[IO.File]::WriteAllText($inputScript, 'say "Azravibe portable Unicode smoke"')
$result = & $exe build $inputScript --runtime --out $asciiOut
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $asciiOut)) { throw "Could not package an app with compiler in a Unicode directory: $result" }
$portable = Join-Path $bin 'portable.exe'
Copy-Item -LiteralPath $asciiOut -Destination $portable
$output = & $portable
if ($LASTEXITCODE -ne 0 -or ($output -join '') -cne 'Azravibe portable Unicode smoke') { throw "Unicode portable launch failed: $output" }
'PASS packaged apps build and launch from Unicode executable directories'
if ($TestWriteOnDisposableRunner) {
    try {
        $original = '%USERPROFILE%\test-bin;C:\Tools'
        Set-UserPath @{ Exists=$true; Value=$original; Kind='ExpandString' }
        $write = & $exe setup-path
        if ($LASTEXITCODE -ne 0 -or ($write -join ' ') -notlike '*Added Azravibe*') { throw "Could not add to PATH: $write" }
        $after = Get-UserPath
        if ($after.Value -cne "$original;$bin" -or $after.Kind -ne 'ExpandString') {
            throw 'New entry, original entries or value type did not round-trip'
        }
        $again = & $exe setup-path
        if ($LASTEXITCODE -ne 0 -or ($again -join ' ') -notlike '*already on your user PATH*' -or !(Same-UserPath $after (Get-UserPath))) {
            throw "Repeat setup was not idempotent: $again"
        }
        $folded = $bin.ToUpperInvariant().Replace('\','/')
        $existing = "$original;""$folded/"""
        Set-UserPath @{ Exists=$true; Value=$existing; Kind='ExpandString' }
        $case = & $exe setup-path
        if ($LASTEXITCODE -ne 0 -or ($case -join ' ') -notlike '*already on your user PATH*' -or (Get-UserPath).Value -cne $existing) {
            throw "Setup duplicated a path with alternative spelling: $case"
        }
        Set-UserPath @{ Exists=$true; Value=5; Kind='DWord' }
        $wrong = & $exe setup-path
        if ($LASTEXITCODE -eq 0 -or (Get-UserPath).Kind -ne 'DWord' -or (Get-UserPath).Value -ne 5) {
            throw "Setup changed a non-string PATH: $wrong"
        }
        'PASS native PATH writer preserves variable syntax, type and prior entries; repeated setup adds no duplicate'
    } finally { Set-UserPath $before }
    if (!(Same-UserPath $before (Get-UserPath)) -or $env:Path -cne $session) { throw 'The disposable runner PATH was not restored' }
}
