param([Parameter(Mandatory)][string]$Compiler,[Parameter(Mandatory)][string]$OutputZip)
$ErrorActionPreference='Stop'
$source = (Get-Item -LiteralPath $Compiler).FullName
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputZip)
if ([IO.Path]::GetExtension($out) -ine '.zip') { throw 'Expected a .zip output path.' }
if ((Test-Path -LiteralPath $out) -or (Test-Path -LiteralPath "$out.sha256")) { throw 'Output already exists.' }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path ([IO.Path]::GetDirectoryName($out)) ('.azra-'+[guid]::NewGuid()+'.zip')
try {
    $zip = [IO.Compression.ZipFile]::Open($tmp,'Create')
    try { [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$source,'azra.exe') | Out-Null }
    finally { $zip.Dispose() }
    (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash | Set-Content -LiteralPath "$tmp.sha256" -Encoding ASCII
    [IO.File]::Move($tmp,$out)
    try { [IO.File]::Move("$tmp.sha256","$out.sha256") }
    catch { Remove-Item -LiteralPath $out; throw }
    Write-Output $out,"$out.sha256"
} finally {
    foreach ($path in @($tmp,"$tmp.sha256")) {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
}
