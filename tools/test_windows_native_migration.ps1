param(
    [Parameter(Mandatory)][string]$Compiler,
    [Parameter(Mandatory)][string]$Reference
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $repo 'install/install-native-preview.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('azra migration ' + [guid]::NewGuid().ToString('N'))
$bin = Join-Path $root 'legacy bin'
$package = Join-Path $root 'native.zip'
$exe = Join-Path $bin 'azra.exe'
$backup = Join-Path $bin 'azra.previous.exe'
$pathBefore = $env:PATH
$userPathBefore = [Environment]::GetEnvironmentVariable('Path','User')
function Hash($File) { (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash }
function Need([bool]$Ok,[string]$Label) {
    if (-not $Ok) { throw "FAILED: $Label" }
    "PASS $Label"
}
function Reject([scriptblock]$Command,[string]$Message) {
    try { & $Command | Out-Null }
    catch { if ($_.Exception.Message -like "*$Message*") { return }; throw }
    throw "Expected rejection: $Message"
}
New-Item -ItemType Directory -Path $bin | Out-Null
Copy-Item -LiteralPath $Reference -Destination $exe
$oldHash = Hash $exe
$newHash = Hash $Compiler
$versionBefore = (& $exe --version) -join ''
Need ($LASTEXITCODE -eq 0 -and $oldHash -cne $newHash) 'different working legacy and preview compilers'
& (Join-Path $repo 'install/package-native-preview.ps1') -Compiler $Compiler -OutputZip $package | Out-Null
Reject { & $installer -Package $package -Upgrade } 'explicit -InstallDir'
Reject { & $installer -Rollback } 'explicit -InstallDir'
Reject { & $installer -InstallDir $bin -Rollback } 'No previous executable'
Reject { & $installer -Package $package -InstallDir $bin } 'already exists'
$invalid = Join-Path $root 'wrong.sha256'
('0' * 64) | Set-Content -LiteralPath $invalid -Encoding ascii
Reject { & $installer -Package $package -Checksum $invalid -InstallDir $bin -Upgrade } 'checksum mismatch'
Need ((Hash $exe) -ceq $oldHash -and -not (Test-Path -LiteralPath $backup)) 'invalid checksum leaves legacy bytes and backup state untouched'
$malformed = Join-Path $root 'malformed.zip'
$notExe = Join-Path $root 'not-an-exe.txt'
'not a compiler' | Set-Content -LiteralPath $notExe -Encoding ascii
Compress-Archive -LiteralPath $notExe -DestinationPath $malformed
(Hash $malformed) | Set-Content -LiteralPath "$malformed.sha256" -Encoding ascii
Reject { & $installer -Package $malformed -InstallDir $bin -Upgrade } 'ZIP root'
Need ((Hash $exe) -ceq $oldHash -and -not (Test-Path -LiteralPath $backup)) 'malformed archive leaves legacy bytes and backup state untouched'

$active = & $installer -Package $package -InstallDir $bin -Upgrade
Need ($active -eq $exe -and (Hash $exe) -ceq $newHash -and (Hash $backup) -ceq $oldHash) 'upgrade installs exact preview and keeps exact legacy backup'
$source = Join-Path $root 'smoke.vibe'
'say "migration verified"' | Set-Content -LiteralPath $source -Encoding ascii
$result = (& $active run $source) -join ''
Need ($LASTEXITCODE -eq 0 -and $result -ceq 'migration verified') 'upgraded preview runs an Azravibe program'
Reject { & $installer -Package $package -InstallDir $bin -Upgrade } 'backup already exists'
Need ((Hash $exe) -ceq $newHash -and (Hash $backup) -ceq $oldHash) 'repeat upgrade cannot overwrite the rollback backup'

$restored = & $installer -InstallDir $bin -Rollback
$oldVersionAgain = (& $restored --version) -join ''
$displaced = @(Get-ChildItem -LiteralPath $bin -File -Filter 'azra.displaced-*.exe')
Need ($LASTEXITCODE -eq 0 -and $oldVersionAgain -ceq $versionBefore -and (Hash $exe) -ceq $oldHash) 'rollback restores a working byte-identical legacy compiler'
Need ($displaced.Count -eq 1 -and (Hash $displaced[0].FullName) -ceq $newHash -and -not (Test-Path -LiteralPath $backup)) 'rollback keeps the displaced preview available'
Need ($env:PATH -ceq $pathBefore -and [Environment]::GetEnvironmentVariable('Path','User') -ceq $userPathBefore) 'migration leaves the shell and user PATH unchanged'
"Windows preview migration passed in $root"
