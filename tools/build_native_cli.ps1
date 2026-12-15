# Builds the Azra-written native CLI (target/azra.exe) from source.
# The Rust host is used ONCE to run bootstrap_cli.vibe; the emitted EXE
# contains only Azra-written compiler, VM and PE code.
param(
    [string]$HostAzra = "$env:LOCALAPPDATA\Azra\bin\azra.exe",
    [string]$Out = "target/azra.exe"
)

$ErrorActionPreference = "Stop"
Push-Location (Split-Path -Parent $PSScriptRoot)

$driver = Join-Path $PSScriptRoot ('_seed_' + [guid]::NewGuid().ToString('N') + '.vibe')
try {
    $imports = @('use "../bootstrap/loader.vibe"', 'use "../bootstrap/codegen.vibe"', 'use "../bootstrap/native_emit.vibe"') -join [Environment]::NewLine
    $kernel = Get-Content -LiteralPath 'tools/bootstrap_kernel.vibe' -Raw
    $source = $imports + [Environment]::NewLine + [Environment]::NewLine + $kernel +
        [Environment]::NewLine + 'set out to native_rebuild_driver with' + [Environment]::NewLine
    $finish = Get-Content -LiteralPath 'tools/bootstrap_cli_seed.vibe' -Raw
    [IO.File]::WriteAllText($driver, $source + [Environment]::NewLine + $finish)
    & $HostAzra run $driver
    if ($LASTEXITCODE -ne 0) { throw "Azravibe seed bootstrap failed with exit $LASTEXITCODE" }

    $json = Get-Content "target/azra_native.json" -Raw | ConvertFrom-Json
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) $Out), [byte[]]$json)
    $len = (Get-Item $Out).Length
    Write-Host "azra.exe written: $len bytes"
}
finally {
    if (Test-Path -LiteralPath $driver) { Remove-Item -LiteralPath $driver }
    Pop-Location
}
