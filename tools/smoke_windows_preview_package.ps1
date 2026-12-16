param(
    [Parameter(Mandatory)][string]$Package,
    [string]$Installer,
    [switch]$RequireRustAbsent
)
$ErrorActionPreference = 'Stop'
$packagePath = (Resolve-Path -LiteralPath $Package).Path
$previousPath = $env:PATH

if ($RequireRustAbsent) {
    if (Get-Command rustup.exe,rustc.exe,cargo.exe -ErrorAction SilentlyContinue) {
        throw 'Rust tools are still available before PATH isolation.'
    }
    $rustHome = if ($env:RUSTUP_HOME) { $env:RUSTUP_HOME } else { Join-Path $env:USERPROFILE '.rustup' }
    if (Get-ChildItem -LiteralPath (Join-Path $rustHome 'toolchains') -Directory -ErrorAction SilentlyContinue) {
        throw 'The standard Rust installation directory still contains a toolchain.'
    }
}

$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe fresh install ' + [guid]::NewGuid().ToString('N'))
$bin = Join-Path $root 'bin'
$sample = Join-Path $root 'sample project'
New-Item -ItemType Directory -Path $sample | Out-Null
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $bundled = -not [string]::IsNullOrWhiteSpace($Installer)
    if ($bundled) {
        $Installer = (Resolve-Path -LiteralPath $Installer).Path
        $adjacent = Join-Path (Split-Path -Parent $Installer) 'azravibe-windows-x64-native-preview.zip'
        if ($adjacent -ine $packagePath) { throw 'Expected the preview ZIP next to the bundled installer.' }
    } else {
        $Installer = Join-Path (Split-Path -Parent $PSScriptRoot) 'install/install-native-preview.ps1'
    }
    $isolatedPath = $env:Path
    $userPath = [Environment]::GetEnvironmentVariable('Path','User')
    Push-Location $sample
    try {
        if ($bundled) { & $Installer -InstallDir $bin }
        else { & $Installer -Package $packagePath -InstallDir $bin }
    } finally { Pop-Location }
    if ($env:Path -cne $isolatedPath) { throw 'A default preview install changed the terminal PATH.' }
    $azra = Join-Path $bin 'azra.exe'

    $activeBin = Join-Path $root 'activated bin'
    $wrongChecksum = Join-Path $root 'wrong.sha256'
    [IO.File]::WriteAllText($wrongChecksum, ('0' * 64))
    $rejected = $false
    try { & $installer -Package $packagePath -Checksum $wrongChecksum -InstallDir $activeBin -AddToSessionPath }
    catch { if ($_.Exception.Message -notlike 'Package checksum mismatch*') { throw }; $rejected = $true }
    if (-not $rejected -or $env:Path -cne $isolatedPath -or (Test-Path -LiteralPath $activeBin)) {
        throw 'A failed activation changed PATH or created an installation.'
    }

    $env:Path = "$isolatedPath;`"$activeBin\`""
    & $installer -Package $packagePath -InstallDir $activeBin -AddToSessionPath
    if ($env:Path -cne "$activeBin;$isolatedPath") {
        throw 'Activation did not put the preview first and deduplicate PATH.'
    }
    $resolved = (Get-Command azra.exe -CommandType Application).Source
    if ($resolved -ine (Join-Path $activeBin 'azra.exe')) {
        throw "The terminal found the wrong compiler: $resolved"
    }
    $activeVersion = & azra.exe --version
    if ($LASTEXITCODE -ne 0 -or ($activeVersion -join '') -notmatch '^Azravibe \S+ \(native Windows x64 preview\)$') {
        throw "The activated preview is not runnable: $activeVersion"
    }
    if ([Environment]::GetEnvironmentVariable('Path','User') -cne $userPath) {
        throw 'Activation changed permanent user PATH.'
    }
    Write-Output 'Preview activation passed without changing permanent PATH.'
    $env:Path = $isolatedPath
    $version = & $azra --version
    if ($LASTEXITCODE -ne 0 -or ($version -join '') -notmatch '^Azravibe \S+ \(native Windows x64 preview\)$') {
        throw "Unexpected compiler version: $version"
    }

    Push-Location $sample
    try {
        & $azra init fresh-preview
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath 'azra.toml' -PathType Leaf)) {
            throw 'The installed compiler could not initialize a project.'
        }
        $library = Join-Path $root 'local math'
        New-Item -ItemType Directory -Path $library | Out-Null
        [IO.File]::WriteAllLines((Join-Path $library 'azra.toml'), @('[package]', 'name = "snapshot_math"', 'version = "0.1.0"', 'entry = "math.vibe"'))
        [IO.File]::WriteAllLines((Join-Path $library 'math.vibe'), @('define product with a, b:', '    give back a * b'))
        & $azra pkg add math --path '../local math'
        if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not link a local package.' }
        [IO.File]::WriteAllLines((Join-Path $sample 'sample test.vibe'), @('use "math"','test "arithmetic":','    set actual to product with 6, 7','    assert equals actual, 42'))
        $previousRegistry = $env:AZRA_REGISTRY
        try {
            $env:AZRA_REGISTRY = $null
            & $azra pkg publish '../local math'
            if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not publish an offline package.' }
            & $azra pkg add 'snapshot_math@=0.1.0'
            if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not add a registry package.' }
            & $azra pkg install
            if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not lock a registry package.' }
            New-Item -ItemType Directory -Path 'nested tests' | Out-Null
            [IO.File]::WriteAllLines((Join-Path $sample 'nested tests/extra.vibe'), @('use "snapshot_math"','test "registry snapshot":','    set result to product with 5, 5','    assert equals result, 25'))
            $result = & $azra test '.'
        } finally { $env:AZRA_REGISTRY = $previousRegistry }
        if ($LASTEXITCODE -ne 0 -or ($result -join ' ') -notmatch 'test files: 2 passed, 0 failed, 0 discovery errors') {
            throw "The installed compiler could not run a project test: $result"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'bad syntax.vibe'), @('note: original line', 'set value to'))
        $diagnostic = & $azra check 'bad syntax.vibe'
        if ($LASTEXITCODE -eq 0 -or ($diagnostic -join [Environment]::NewLine) -notmatch 'bad syntax\.vibe:2: error: expected a value after to in assignment') {
            throw "The installed compiler did not report the expected source location: $diagnostic"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'runtime fault.vibe'), @('note: original line', 'say 42 / 0'))
        $runtime = & $azra run 'runtime fault.vibe'
        if ($LASTEXITCODE -eq 0 -or ($runtime -join [Environment]::NewLine) -notmatch 'runtime fault\.vibe:2: runtime error: division by zero') {
            throw "The installed interpreter did not report the expected runtime location: $runtime"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'pagination.vibe'), @('use "std/pagination"','use "std/pagination.vibe"','set values to 1, 2, 3, 4','set second to page_of with values, 2, 2','say item 1 of second, item 2 of second'))
        $pages = & $azra run 'pagination.vibe'
        if ($LASTEXITCODE -ne 0 -or ($pages -join '').Trim() -cne '3 4') {
            throw "The installed compiler could not use its embedded standard library: $pages"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'set operations.vibe'), @('use "std/set"','set left to 1, 1, 2','set right to 2, 3','set all_values to union with left, right','say join all_values with ","'))
        $values = & $azra run 'set operations.vibe'
        if ($LASTEXITCODE -ne 0 -or ($values -join '').Trim() -cne '1,2,3') {
            throw "The installed compiler could not use its embedded set module: $values"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'stack operations.vibe'), @('use "std/stack"','set values to empty list','set values to push with values, 42','say pop with values','say size with values'))
        $stack = & $azra run 'stack operations.vibe'
        if ($LASTEXITCODE -ne 0 -or ($stack -join ',') -cne '42,0') {
            throw "The installed compiler could not use its embedded stack module: $stack"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'callback.vibe'), @('use "std/collections"','define twice with n:','    give back n * 2','set input to range with 3','set mapped to map_list with input, twice','say join mapped with ","'))
        $mapResult = & $azra run 'callback.vibe'
        if ($LASTEXITCODE -ne 0 -or ($mapResult -join '').Trim() -cne '0,2,4') {
            throw "The installed compiler could not map with an embedded-library callback: $mapResult"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'string helpers.vibe'), @('use "std/string"','say starts_with_text with "hello", ""','say pad_left with "cat", 5, "."'))
        $strings = & $azra run 'string helpers.vibe'
        if ($LASTEXITCODE -ne 0 -or ($strings -join ',') -cne 'true,..cat') {
            throw "The installed compiler could not use its embedded string helpers: $strings"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'search sample.vibe'), @('use "std/search"','say highlight with "Hello world", "WORLD"'))
        $search = & $azra run 'search sample.vibe'
        if ($LASTEXITCODE -ne 0 -or ($search -join '').Trim() -cne 'true') {
            throw "The installed compiler could not use its embedded search module: $search"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'json helpers.vibe'), @('use "std/json"','say is_json with "null"','say is_json with "[1,]"'))
        $json = & $azra run 'json helpers.vibe'
        if ($LASTEXITCODE -ne 0 -or ($json -join ',') -cne 'true,false') {
            throw "The installed compiler could not distinguish null from malformed JSON: $json"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'validate sample.vibe'), @('use "std/validate"','set rules to empty map','set key "email" of rules to is_email','set row to empty map','set key "email" of row to "missing-at-sign"','try:','    say validate_row with row, rules','if error as issue:','    say issue'))
        $validation = & $azra run 'validate sample.vibe'
        if ($LASTEXITCODE -ne 0 -or ($validation -join '').Trim() -cne 'validation failed for email') {
            throw "The installed compiler could not catch an embedded validation failure: $validation"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'localized template.vibe'), @('use "std/template"','use "std/i18n"','set row to empty map','set key "name" of row to "Nawid"','set catalog to empty map','set catalog to add_translation with catalog, "en", "label", "Hi \{\{name\}\}"','set template_text to translate with catalog, "en", "label", "fallback"','say render with template_text, row'))
        $localized = & $azra run 'localized template.vibe'
        if ($LASTEXITCODE -ne 0 -or ($localized -join '').Trim() -cne 'Hi Nawid') {
            throw "The installed compiler could not localize a bundled template: $localized"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'priority queue.vibe'), @('use "std/priority"','set jobs to empty list','set jobs to enqueue with jobs, "later", 1','set jobs to enqueue with jobs, "now", 2','say dequeue with jobs','say dequeue with jobs','say dequeue with jobs'))
        $priority = & $azra run 'priority queue.vibe'
        if ($LASTEXITCODE -ne 0 -or ($priority -join ',') -cne 'now,later,null') {
            throw "The installed compiler could not use its bundled priority queue: $priority"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'start events.vibe'), @(
            'set total to 1',
            'when game starts:', '    add 1 to total',
            'when demo pressed:', '    add 2 to total', '    say total'
        ))
        $eventResult = & $azra run 'start events.vibe' --trigger 'demo pressed' '--trigger=DEMO PRESSED.'
        if ($LASTEXITCODE -ne 0 -or ($eventResult -join ',') -cne '4,6') {
            throw "The installed compiler could not run startup and repeated events: $eventResult"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'frame timers.vibe'), @(
            'when game updates:', '    say "frame"',
            'after 0.025 seconds:', '    say "once"',
            'every 0.025 seconds:', '    say "repeat"'
        ))
        $timerResult = & $azra run 'frame timers.vibe' --ticks=3
        if ($LASTEXITCODE -ne 0 -or ($timerResult -join ',') -cne 'frame,frame,once,repeat,frame,repeat') {
            throw "The installed compiler could not run virtual frame timers: $timerResult"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'decimals.vibe'), @(
            'say 1.25 + 2','say 1 / 2','say 1.0 / 2',
            'say to json parse json "[1.25,-0.5,2e3]"',
            'when game updates with delta_time:', '    say delta_time * 60'
        ))
        $decimalResult = & $azra run 'decimals.vibe' --ticks=1
        if ($LASTEXITCODE -ne 0 -or ($decimalResult -join ';') -cne '3.25;0;0.5;[1.25,-0.5,2000];1') {
            throw "The installed compiler could not run decimal math, JSON, and frame timing: $decimalResult"
        }
        $result = & $azra run 'main.vibe'
        if ($LASTEXITCODE -ne 0 -or ($result -join '').Trim() -cne 'Hello from Azravibe!') {
            throw "The installed compiler could not run the example: $result"
        }
        $portable = Join-Path $root 'standalone apps'
        New-Item -ItemType Directory -Path $portable | Out-Null
        $cases = @(
            @{ Source = 'priority queue.vibe'; Name = 'queue'; Expected = 'now,later,null' }
            @{ Source = 'validate sample.vibe'; Name = 'validation'; Expected = 'validation failed for email' }
            @{ Source = 'callback.vibe'; Name = 'callback'; Expected = '0,2,4' }
        )
        foreach ($case in $cases) {
            $app = Join-Path $portable ($case.Name + '.exe')
            & $azra build $case.Source --out $app
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $app -PathType Leaf)) {
                throw "Standalone build failed for $($case.Source)"
            }
            Push-Location $portable
            try {
                $output = & $app
                if ($LASTEXITCODE -ne 0 -or ($output -join ',') -cne $case.Expected) {
                    throw "Standalone launch failed for $($case.Source): $output"
                }
            } finally {
                Pop-Location
            }
        }
        $forcedApp = Join-Path $portable 'forced runtime.exe'
        & $azra build 'main.vibe' --runtime --out $forcedApp
        if ($LASTEXITCODE -ne 0) { throw 'Explicit runtime build failed.' }
        Push-Location $portable
        try {
            $output = & $forcedApp
            if ($LASTEXITCODE -ne 0 -or ($output -join '') -cne 'Hello from Azravibe!') {
                throw "Explicit runtime app failed: $output"
            }
        } finally {
            Pop-Location
        }
        $broken = Join-Path $portable 'invalid length.exe'
        $bytes = [IO.File]::ReadAllBytes($forcedApp)
        [BitConverter]::GetBytes([long]8388609).CopyTo($bytes, $bytes.Length - 16)
        [IO.File]::WriteAllBytes($broken,$bytes)
        $brokenOutput = & $broken --version
        if ($LASTEXITCODE -ne 1 -or ($brokenOutput -join '') -cne 'could not read the standalone program') {
            throw "Invalid standalone footer was not rejected safely: $brokenOutput"
        }
        [IO.File]::WriteAllLines((Join-Path $sample 'say lines.vibe'), @('say "first"','say 42','say ""','say "last"'))
        & $azra build 'say lines.vibe' --out 'say lines.exe'
        if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not build the output fixture.' }
        $lines = & '.\say lines.exe'
        if ($LASTEXITCODE -ne 0 -or ($lines -join ';') -cne 'first;42;;last') {
            throw "Standalone line breaks did not survive fresh install: $lines"
        }
        & $azra build 'main.vibe' --out 'hello world.exe'
        if ($LASTEXITCODE -ne 0) { throw 'The installed compiler could not build the example.' }
        $result = & '.\hello world.exe'
        if ($LASTEXITCODE -ne 0 -or ($result -join '').Trim() -cne 'Hello from Azravibe!') {
            throw "The standalone example failed: $result"
        }
    } finally {
        Pop-Location
    }
    $prompt = @('set stored to 20', 'say stored + 22', ':quit') | & $azra repl
    if ($LASTEXITCODE -ne 0 -or ($prompt -join [Environment]::NewLine) -notmatch 'azra> 42') {
        throw "The installed compiler could not run a stateful REPL session: $prompt"
    }
    $line = @('Azravibe') | & $azra eval 'set answer to read line
say "Hello", answer'
    if ($LASTEXITCODE -ne 0 -or ($line -join '') -cne 'Hello Azravibe') {
        throw "The installed compiler could not read standard input: $line"
    }
    Write-Output "Fresh install, project test, run, standalone build, and REPL passed: $version"
} finally {
    $env:PATH = $previousPath
}
