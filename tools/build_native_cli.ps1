# Builds the Azra-written native CLI (target/azra.exe) from source.
# The Rust host is used ONCE to run bootstrap_cli.vibe; the emitted EXE
# contains only Azra-written compiler, VM and PE code.
param(
    [string]$HostAzra = "$env:LOCALAPPDATA\Azra\bin\azra.exe",
    [string]$Out = "target/azra.exe"
)

$ErrorActionPreference = "Stop"
Push-Location (Split-Path -Parent $PSScriptRoot)

try {
    & $HostAzra run tools/bootstrap_cli.vibe
    if ($LASTEXITCODE -ne 0) { throw "bootstrap_cli.vibe failed with exit $LASTEXITCODE" }

    $json = Get-Content "target/azra_native.json" -Raw | ConvertFrom-Json
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) $Out), [byte[]]$json)
    $len = (Get-Item $Out).Length
    Write-Host "azra.exe written: $len bytes"
}
finally {
    Pop-Location
}
