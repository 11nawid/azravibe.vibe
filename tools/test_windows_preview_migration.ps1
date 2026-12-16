[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Package,
    [Parameter(Mandatory)][string]$FallbackCompiler
)
$ErrorActionPreference = 'Stop'
$packagePath = (Get-Item -LiteralPath $Package).FullName
$fallbackPath = (Get-Item -LiteralPath $FallbackCompiler).FullName
$installer = Join-Path (Split-Path -Parent $PSScriptRoot) 'install/install-native-preview.ps1'
$originalPath = $env:Path
$originalUserPath = [Environment]::GetEnvironmentVariable('Path', 'User')
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe migration ' + [guid]::NewGuid().ToString('N'))
$bin = Join-Path $root 'existing install'
$exe = Join-Path $bin 'azra.exe'
$backup = Join-Path $bin 'azra.previous.exe'
$probe = Join-Path $root 'smoke test.vibe'

function Assert-Probe([string]$Compiler) {
    $output = & $Compiler run $probe
    if ($LASTEXITCODE -ne 0 -or ($output -join '').Trim() -cne '42') {
        throw "The copied compiler could not run the migration probe: $output"
    }
}
function Assert-Hash([string]$Path, [string]$Expected) {
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -cne $Expected) {
        throw "Unexpected compiler bytes at $Path."
    }
}

try {
    [IO.Directory]::CreateDirectory($bin) | Out-Null
    [IO.File]::Copy($fallbackPath, $exe)
    [IO.File]::WriteAllText($probe, "say 42`n")
    $previous = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    $env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
    $isolatedPath = $env:Path
    Assert-Probe $exe

    $badChecksum = Join-Path $root 'invalid.sha256'
    $good = (Get-Content -LiteralPath "$packagePath.sha256" -Raw).Trim()
    $digit = if ($good.StartsWith('0')) { '1' } else { '0' }
    [IO.File]::WriteAllText($badChecksum, $digit + $good.Substring(1))
    $rejected = $false
    try { & $installer -Package $packagePath -Checksum $badChecksum -InstallDir $bin -Upgrade -AddToSessionPath }
    catch { if ($_.Exception.Message -notlike 'Package checksum mismatch*') { throw }; $rejected = $true }
    if (-not $rejected -or (Test-Path -LiteralPath $backup) -or $env:Path -cne $isolatedPath) {
        throw 'A rejected upgrade changed the install or terminal PATH.'
    }
    Assert-Hash $exe $previous

    & $installer -Package $packagePath -InstallDir $bin -Upgrade -AddToSessionPath | Out-Null
    $upgraded = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    if ($upgraded -ceq $previous) { throw 'The test needs a different fallback and preview compiler.' }
    Assert-Hash $backup $previous
    if ((Get-Command azra.exe -CommandType Application).Source -ine $exe) {
        throw 'The upgraded preview is not first in terminal PATH.'
    }
    $version = & $exe --version
    if ($LASTEXITCODE -ne 0 -or ($version -join '') -notmatch '^Azravibe \S+ \(native Windows x64 preview\)$') {
        throw "The upgraded compiler did not identify itself as the self-hosted preview: $version"
    }
    Assert-Probe $exe

    $rejected = $false
    try { & $installer -Package $packagePath -InstallDir $bin -Upgrade }
    catch { if ($_.Exception.Message -notlike 'A backup already exists*') { throw }; $rejected = $true }
    if (-not $rejected) { throw 'A second upgrade was allowed to overwrite the rollback point.' }
    Assert-Hash $backup $previous
    Assert-Hash $exe $upgraded

    & $installer -InstallDir $bin -Rollback | Out-Null
    Assert-Hash $exe $previous
    $displaced = @(Get-ChildItem -LiteralPath $bin -Filter 'azra.displaced-*.exe')
    if ($displaced.Count -ne 1 -or (Test-Path -LiteralPath $backup)) {
        throw 'Rollback did not preserve the displaced preview as expected.'
    }
    Assert-Hash $displaced[0].FullName $upgraded
    Assert-Probe $exe
    if ([Environment]::GetEnvironmentVariable('Path', 'User') -cne $originalUserPath) {
        throw 'Migration changed permanent user PATH.'
    }
    Write-Output 'Windows upgrade, package rejection, and byte-identical rollback passed.'
} finally {
    $env:Path = $originalPath
    # A short-lived fixture, never an actual install or a user-provided destination.
    if (Test-Path -LiteralPath $root) {
        $resolved = (Resolve-Path -LiteralPath $root).Path
        $expectedRoot = [IO.Path]::GetFullPath($root)
        $parent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([char]'\')
        if ($resolved -ieq $expectedRoot -and (Split-Path -Parent $resolved) -ieq $parent) {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
