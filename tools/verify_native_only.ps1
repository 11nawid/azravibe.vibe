param([Parameter(Mandatory)][string]$Seed)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not [IO.Path]::IsPathRooted($Seed)) { $Seed = Join-Path $repo $Seed }
$Seed = (Resolve-Path -LiteralPath $Seed).Path
$stage = Join-Path $repo ("target/native-only-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
foreach ($dir in @('bootstrap','bootstrap/tests','tools','target')) {
    New-Item -ItemType Directory -Path (Join-Path $stage $dir) | Out-Null
}
foreach ($dir in @('bootstrap','bootstrap/tests','tools')) {
    Get-ChildItem -LiteralPath (Join-Path $repo $dir) -File -Filter '*.vibe' |
        Where-Object Name -NE 'combined.vibe' |
        Copy-Item -Destination (Join-Path $stage $dir)
}
foreach ($dir in @('std','examples')) {
    Copy-Item -LiteralPath (Join-Path $repo $dir) -Destination (Join-Path $stage $dir) -Recurse
}
New-Item -ItemType Directory -Path (Join-Path $stage 'editors/vscode/syntaxes') -Force | Out-Null
foreach ($asset in @('package.json','extension.js','language-configuration.json','syntaxes/vibe.tmLanguage.json')) {
    Copy-Item -LiteralPath (Join-Path $repo "editors/vscode/$asset") -Destination (Join-Path $stage "editors/vscode/$asset")
}
Copy-Item -LiteralPath $Seed -Destination (Join-Path $stage 'seed.exe')
$oldPath = $env:Path
Push-Location $stage
try {
    $env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
    if (Get-Command azra,rustc,cargo -ErrorAction SilentlyContinue) {
        throw 'An installed Azra or Rust tool is still on PATH'
    }
    function Build-Generation([string]$Compiler, [string]$Output) {
        $payload = Join-Path $stage 'target/azra_native.bin'
        $before = $null
        if (Test-Path -LiteralPath $payload) { $before = (Get-Item -LiteralPath $payload).LastWriteTimeUtc }
        & $Compiler bootstrap
        if ($LASTEXITCODE -ne 0) { throw "Bootstrap failed with exit $LASTEXITCODE" }
        $after = Get-Item -LiteralPath $payload
        if ($before -and $after.LastWriteTimeUtc -le $before) { throw 'Bootstrap did not replace its payload' }
        $bytes = [IO.File]::ReadAllBytes($payload)
        if ($bytes.Length -lt 512 -or $bytes[0] -ne 77 -or $bytes[1] -ne 90) { throw 'Expected a Windows PE executable' }
        [IO.File]::WriteAllBytes((Join-Path $stage $Output), $bytes)
    }
    Write-Output "Stage: $stage"
    Write-Output 'Rebuilding with the native seed...'
    Build-Generation '.\seed.exe' 'gen2.exe'
    $stdlibProbeDir = Join-Path $stage 'isolated-stdlib-probe'
    New-Item -ItemType Directory -Path $stdlibProbeDir | Out-Null
    [IO.File]::WriteAllLines((Join-Path $stdlibProbeDir 'probe.vibe'), @('use "std/pagination"','use "std/set"','use "std/stack"','use "std/collections"','use "std/string"','use "std/search"','use "std/json"','use "std/validate"','define twice with n:','    give back n * 2','set left to 1, 2','set right to 2, 3','set all_values to union with left, right','set first_page to page_of with all_values, 2, 1','say join first_page with ","','set items to empty list','set items to push with items, 42','say pop with items','set values to range with 3','set mapped to map_list with values, twice','say join mapped with ","','say starts_with_text with "hello", ""','say highlight with "Hello world", "WORLD"','say is_json with "null"','say is_json with "[1,]"','say is_email with "hello@example.test"'))
    Push-Location $stdlibProbeDir
    try {
        $result = & (Join-Path $stage 'gen2.exe') run 'probe.vibe'
        if ($LASTEXITCODE -ne 0 -or ($result -join ';').Trim() -cne '1,2;42;0,2,4;true;true;true;false;true') {
            throw "Rust-free gen2 could not import its bundled standard library: $result"
        }
    } finally { Pop-Location }
    Write-Output 'Rust-free compiler bundled-library probe passed.'
    Write-Output 'Rebuilding with gen2...'
    Build-Generation '.\gen2.exe' 'gen3.exe'
    if ((Get-FileHash .\gen2.exe).Hash -ne (Get-FileHash .\gen3.exe).Hash) {
        throw 'Native generations are not byte-identical'
    }
    Set-Content -LiteralPath 'target/native_smoke.vibe' -Encoding ascii -Value 'say "AZRA NATIVE SMOKE"'
    $result = & .\gen3.exe check target/native_smoke.vibe
    if ($LASTEXITCODE -ne 0 -or ($result -join ' ') -notmatch '(?:[2-9]|[1-9]\d+) instructions') {
        throw "Native check did not compile the smoke program: $result"
    }
    $result = & .\gen3.exe run target/native_smoke.vibe
    if ($LASTEXITCODE -ne 0 -or ($result -join '').Trim() -ne 'AZRA NATIVE SMOKE') {
        throw "Native run produced incorrect output: $result"
    }
    foreach ($verb in @('check','run','build')) {
        & .\gen3.exe $verb target/nonexistent.vibe
        if ($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath "target/nonexistent.vibe")) { throw "Native $verb accepted or created a missing file" }
    }
    & .\gen3.exe build target/native_smoke.vibe --out target/native_smoke.exe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath 'target/native_smoke.exe')) {
        throw 'Native build did not write to the requested output path'
    }
    $result = & .\target\native_smoke.exe
    if ($LASTEXITCODE -ne 0 -or ($result -join '').Trim() -ne 'AZRA NATIVE SMOKE') {
        throw "Generated executable produced incorrect output: $result"
    }
    [IO.File]::WriteAllLines((Join-Path $stage 'target/native_decimal_smoke.vibe'), @(
        'say 1.25 + 2',
        'say 1 / 2',
        'say to json parse json "[1.25,-0.5,2e3]"',
        'when game updates with delta_time:',
        '    say delta_time * 60'
    ))
    $decimalResult = & .\gen3.exe run target/native_decimal_smoke.vibe --ticks=1
    if ($LASTEXITCODE -ne 0 -or ($decimalResult -join ';') -cne '3.25;0;[1.25,-0.5,2000];1') {
        throw "Rust-free gen3 produced incorrect decimal output: $decimalResult"
    }
    Write-Output 'AZRA_INTEGRATED_VERIFY_CORE_PASS'
    $result = & .\gen3.exe test --bootstrap
    if ($LASTEXITCODE -ne 0 -or ($result -join ' ') -notmatch 'test programs passed:\s*7\b') {
        throw "Native test did not pass all seven fixtures: $result"
    }
    Write-Output 'Rust-free native rebuild and smoke tests passed.'
} finally {
    Pop-Location
    $env:Path = $oldPath
}
