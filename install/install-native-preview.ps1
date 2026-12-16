[CmdletBinding(DefaultParameterSetName='Install')]
param(
    [Parameter(ParameterSetName='Install')][string]$Package = (Join-Path $PSScriptRoot 'azravibe-windows-x64-native-preview.zip'),
    [Parameter(ParameterSetName='Install')][string]$Checksum,
    [Parameter(ParameterSetName='Install')][switch]$Upgrade,
    [Parameter(ParameterSetName='Install')][switch]$AddToSessionPath,
    [Parameter(Mandatory,ParameterSetName='Rollback')][switch]$Rollback,
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'AzravibePreview\bin')
)
$ErrorActionPreference='Stop'
if (($Upgrade -or $Rollback) -and -not $PSBoundParameters.ContainsKey('InstallDir')) {
    throw 'Upgrade and rollback require an explicit -InstallDir.'
}
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($InstallDir)
$destination = [IO.Path]::GetFullPath($destination).TrimEnd([char]'\')
if ($destination -eq [IO.Path]::GetPathRoot($destination).TrimEnd([char]'\')) {
    throw 'Choose an installation directory below the drive root.'
}
if ($AddToSessionPath -and $destination.IndexOfAny([char[]]';"') -ge 0) {
    throw 'Choose an installation directory without semicolons or quotes to add it to PATH.'
}
$exe = Join-Path $destination 'azra.exe'
$backup = Join-Path $destination 'azra.previous.exe'

function Assert-RegularFile([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Expected a regular file at $Path."
    }
}
$hasher = [Security.Cryptography.SHA256]::Create()
try { $key = [BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($destination.ToUpperInvariant()))).Replace('-','') }
finally { $hasher.Dispose() }
$mutex = [Threading.Mutex]::new($false, "Local\AzravibePreview-$key")
$locked = $false
try {
    try { $locked = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw "Another Azravibe preview operation is using $destination." }

    if ($Rollback) {
        if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) { throw "No previous executable exists at $backup." }
        Assert-RegularFile $backup
        Assert-RegularFile $exe
        $displaced = Join-Path $destination ("azra.displaced-" + [guid]::NewGuid().ToString('N') + ".exe")
        [IO.File]::Replace($backup,$exe,$displaced)
        Write-Host "Restored $exe. The displaced compiler is saved at $displaced. PATH was not changed."
        Write-Output $exe
        return
    }

    if ($Upgrade) {
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "No existing executable at $exe. Omit -Upgrade for a fresh install." }
        Assert-RegularFile $exe
        if (Test-Path -LiteralPath $backup) { throw "A backup already exists at $backup. Keep it safe before upgrading again." }
    } elseif (Test-Path -LiteralPath $exe) {
        throw "An executable already exists at $exe. Choose a fresh InstallDir."
    }

    $zip = (Get-Item -LiteralPath $Package).FullName
    if (-not $Checksum) { $Checksum = "$zip.sha256" }
    $expected = (Get-Content -LiteralPath $Checksum -Raw).Trim()
    if ($expected -notmatch '\A[0-9a-fA-F]{64}\z') { throw 'Expected one SHA-256 digest in the checksum file.' }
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
                if ($Upgrade) {
                    [IO.File]::Replace($tmp,$exe,$backup)
                    Write-Host "Previous executable preserved at $backup."
                } else {
                    [IO.File]::Move($tmp,$exe)
                }
            } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp } }
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }
    if ($AddToSessionPath) {
        # Prefer this explicit preview selection without editing the registry or global PATH.
        $remaining = @($env:Path -split ';' | Where-Object {
            -not [string]::IsNullOrWhiteSpace($_) -and
            $_.Trim().Trim([char]'"').Replace('/','\').TrimEnd([char]'\') -ine $destination
        })
        $env:Path = (@($destination) + $remaining) -join ';'
        Write-Host "Azravibe native preview installed at $exe. Added to this terminal's PATH only."
    } else {
        Write-Host "Azravibe native preview installed at $exe. PATH was not changed."
    }
    Write-Output $exe
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
