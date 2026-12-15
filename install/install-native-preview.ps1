param(
    [Parameter(Mandatory)][string]$Package,
    [string]$Checksum,
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'AzravibePreview\bin')
)
$ErrorActionPreference='Stop'
$zip = (Get-Item -LiteralPath $Package).FullName
if (-not $Checksum) { $Checksum = "$zip.sha256" }
$expected = (Get-Content -LiteralPath $Checksum -Raw).Trim()
if ($expected -notmatch '\A[0-9a-fA-F]{64}\z') { throw 'Expected one SHA-256 digest in the checksum file.' }
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallDir)
$exe = Join-Path $destination 'azra.exe'
if (Test-Path -LiteralPath $exe) { throw "An executable already exists at $exe. Choose a fresh InstallDir." }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
# Prevent writes while checking the digest and extracting the verified stream.
$stream = [IO.File]::Open($zip,'Open','Read','Read')
try {
    $actual = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
    if ($expected -ine $actual) { throw 'Package checksum mismatch. Nothing was installed.' }
    $stream.Position = 0
    $archive = [IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Read,$true)
    try {
        if ($archive.Entries.Count -ne 1 -or $archive.Entries[0].FullName -cne 'azra.exe' -or
            $archive.Entries[0].Length -eq 0) { throw 'Expected exactly one nonempty azra.exe at the ZIP root.' }
        [IO.Directory]::CreateDirectory($destination) | Out-Null
        $tmp = Join-Path $destination ('.azra-'+[guid]::NewGuid()+'.tmp')
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.Entries[0],$tmp,$false)
            [IO.File]::Move($tmp,$exe)
        } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp } }
    } finally { $archive.Dispose() }
} finally { $stream.Dispose() }
Write-Host "Azravibe native preview installed at $exe. PATH was not changed."
Write-Output $exe
