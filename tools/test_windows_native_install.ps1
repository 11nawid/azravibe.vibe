param(
    [Parameter(Mandatory)][string]$Compiler,
    [switch]$ExpectVersion
)
$ErrorActionPreference='Stop'
$root = Split-Path -Parent $PSScriptRoot
$initialPath = $env:Path
$temp = Join-Path $env:TEMP ('azra-preview-'+[guid]::NewGuid())
[IO.Directory]::CreateDirectory($temp) | Out-Null
$work = if ($ExpectVersion) { Join-Path $temp 'directory with spaces' } else { $temp }
[IO.Directory]::CreateDirectory($work) | Out-Null
$package = Join-Path $work 'preview.zip'
$bin = Join-Path $work 'bin'
$bad = Join-Path $work 'rejected'
$source = Join-Path $work 'smoke.vibe'
$output = Join-Path $work 'smoke.exe'
$malformed = Join-Path $work 'malformed.zip'
function Assert-Rejected([scriptblock]$Action,[string]$Expected) {
    try { & $Action | Out-Null } catch { if ($_.Exception.Message -like "*$Expected*") { return }; throw }
    throw "Expected rejection: $Expected"
}
try {
    & "$root\install\package-native-preview.ps1" -Compiler $Compiler -OutputZip $package | Out-Null
    $exe = & "$root\install\install-native-preview.ps1" -Package $package -InstallDir $bin
    Assert-Rejected { & "$root\install\install-native-preview.ps1" -Package $package -InstallDir $bin } 'already exists'
    if (($env:Path -cne $initialPath) -or
        ((Get-FileHash -LiteralPath $Compiler).Hash -cne (Get-FileHash -LiteralPath $exe).Hash)) { throw 'Install changed PATH or compiler bytes.' }
    if ($ExpectVersion) {
        $version = & $exe --version
        if ($LASTEXITCODE -ne 0 -or $version -notmatch '^Azravibe \S+ \(native Windows x64 preview\)$') {
            throw "Unexpected version: $version"
        }
    }
    'say "preview smoke passed"' | Set-Content -LiteralPath $source -Encoding ASCII
    $actual = & $exe run $source
    if ($LASTEXITCODE -ne 0 -or "$actual" -cne 'preview smoke passed') { throw "Unexpected compiler output: $actual" }
    & $exe build $source --out $output | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $output)) { throw 'Preview build failed.' }
    $actual = & $output
    if ($LASTEXITCODE -ne 0 -or "$actual" -cne 'preview smoke passed') { throw "Unexpected built program output: $actual" }

    '0'*64 | Set-Content -LiteralPath "$package.sha256"
    Assert-Rejected { & "$root\install\install-native-preview.ps1" -Package $package -InstallDir $bad } 'checksum mismatch'
    Compress-Archive -LiteralPath $source -DestinationPath $malformed
    (Get-FileHash -LiteralPath $malformed).Hash | Set-Content -LiteralPath "$malformed.sha256" -Encoding ASCII
    Assert-Rejected { & "$root\install\install-native-preview.ps1" -Package $malformed -InstallDir $bad } 'ZIP root'
    if (Test-Path -LiteralPath $bad) { throw 'Invalid packages left an install directory.' }
    'Native Windows preview installer passed.'
} finally {
    # These paths are fixed children of the fresh test workspace, never user inputs.
    foreach ($p in @($source,$output,$package,"$package.sha256",$malformed,"$malformed.sha256",(Join-Path $bin 'azra.exe'),$bin,$work,$temp)) {
        if ($p -and (Test-Path -LiteralPath $p) -and $p.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase)) {
            try {
                if ([IO.Directory]::Exists($p)) { [IO.Directory]::Delete($p) } else { [IO.File]::Delete($p) }
            } catch { Write-Warning "Temporary test path retained: $p" }
        }
    }
}
