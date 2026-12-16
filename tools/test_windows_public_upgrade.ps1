param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference = 'Stop'
$packagePath = (Resolve-Path -LiteralPath $Package).Path
# Pin the actual release assets, not a rebuild from today's source.
$release = 'https://github.com/11nawid/azravibe.vibe/releases/download/v0.0.9'
$assets = [ordered]@{
    'azra-windows-x86_64-v009.zip' = '3903ba4b8a64e0bd79d8dc74e98623cbb70ba035b80a3aea8a24f0e4c2f86a66'
    'azra-windows-x86_64.zip' = 'd4fc2b8e1ac29cef51db170778cf58bbb39580ac97de9fbf0d1322dd20deb42c'
}
$stage = Join-Path (Split-Path -Parent $packagePath) ('public-migration-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
foreach ($name in $assets.Keys) {
    $zip = Join-Path $stage $name
    Invoke-WebRequest -Uri "$release/$name" -OutFile $zip -TimeoutSec 90
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ine $assets[$name]) {
        throw "Published v0.0.9 package digest did not match: $name"
    }
    $exe = Join-Path $stage "$name.exe"
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $entries = @($archive.Entries | Where-Object { $_.Name -ceq 'azra.exe' -and $_.Length -gt 0 })
        if ($entries.Count -ne 1) { throw "Expected one compiler in $name." }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0],$exe,$false)
    } finally { $archive.Dispose() }
    Write-Output "Testing published package: $name"
    & (Join-Path $PSScriptRoot 'test_windows_preview_migration.ps1') -Package $packagePath -FallbackCompiler $exe
}
