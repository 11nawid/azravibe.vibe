param(
    [string]$Compiler = 'target/azra_project_test_candidate.exe',
    [string]$Reference = 'target/release/azra.exe',
    [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$pwsh = (Get-Process -Id $PID).Path
if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'Run the native preview checks with PowerShell 7.' }

function Resolve-Compiler([string]$Path) {
    if (-not [IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $repo $Path }
    (Resolve-Path -LiteralPath $Path).Path
}
$Compiler = Resolve-Compiler $Compiler
$Reference = Resolve-Compiler $Reference

function Invoke-Gate([string]$Script, [string[]]$Arguments) {
    Write-Output "== $Script =="
    & $pwsh -NoProfile -File (Join-Path $PSScriptRoot $Script) @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Script failed with exit code $LASTEXITCODE." }
}

Invoke-Gate 'test_windows_compat.ps1' @('-Reference',$Reference,'-Native',$Compiler)
Invoke-Gate 'test_windows_map_members.ps1' @('-Reference',$Reference,'-Compiler',$Compiler)
Invoke-Gate 'test_windows_setup_path.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_windows_setup_vscode.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_windows_native_cli.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_source_diagnostics.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_runtime_locations.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_json.ps1' @('-Native',$Compiler)
Invoke-Gate 'test_native_project_tests.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_project_test_folders.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_project_init.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_local_packages.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_package_registry.ps1' @('-Compiler',$Compiler)
Invoke-Gate 'test_native_repl.ps1' @('-Compiler',$Compiler)
& node (Join-Path $PSScriptRoot 'test_native_lsp.cjs') $Compiler
if ($LASTEXITCODE -ne 0) { throw 'Native language-server smoke test failed.' }
Push-Location $repo
try {
    $dispatch = & $Compiler run tools/test_gui_event_dispatch.vibe
    $expected = @('setup','1 17 Greet','1 99','3 0 closed','2 99','GUI dispatch passed')
    if ($LASTEXITCODE -ne 0 -or ($dispatch -join '|') -cne ($expected -join '|')) {
        throw "Native GUI dispatch failed: $dispatch"
    }
    $dispatch
    $httpMapping = & $Compiler run tools/test_http_request.vibe
    if ($LASTEXITCODE -ne 0 -or ($httpMapping -join '|') -cne 'HTTP request mapping passed') {
        throw "HTTP request mapping failed: $httpMapping"
    }
    $httpMapping
} finally { Pop-Location }
$previousPath = $env:PATH
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    if (Get-Command azra,rustc,cargo -ErrorAction SilentlyContinue) {
        throw 'The isolated installer test can still find an installed Azravibe or Rust tool.'
    }
    Invoke-Gate 'test_windows_native_install.ps1' @('-Compiler',$Compiler,'-ExpectVersion')
    Invoke-Gate 'test_windows_native_migration.ps1' @('-Compiler',$Compiler,'-Reference',$Reference)
    if ($Rebuild) { Invoke-Gate 'verify_native_only.ps1' @('-Seed',$Compiler) }
} finally { $env:PATH = $previousPath }

Write-Output 'Windows native preview gates passed.'
