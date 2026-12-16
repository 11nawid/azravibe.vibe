param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe editor ' + [guid]::NewGuid().ToString('N'))
$work = Join-Path $root 'work'
$root = Join-Path $root ('nested-' + ('a' * 150))
$profileDir = Join-Path $root ('test ' + [char]0x65E5 + [char]0x672C)
[IO.Directory]::CreateDirectory($profileDir) | Out-Null
[IO.Directory]::CreateDirectory($work) | Out-Null

function Invoke-Setup([string[]]$Options=@()) {
    $info = [Diagnostics.ProcessStartInfo]::new($exe)
    $info.WorkingDirectory = $work
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.Environment['USERPROFILE'] = $profileDir
    $info.Environment['HOME'] = $profileDir
    $info.Environment['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($arg in (@('setup-vscode') + $Options)) { $info.ArgumentList.Add($arg) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (!$proc.WaitForExit(20000)) {
            $proc.Kill(); $proc.WaitForExit()
            throw 'Editor setup did not exit'
        }
        [pscustomobject]@{ Exit=$proc.ExitCode; Text=$stdout.GetAwaiter().GetResult()+$stderr.GetAwaiter().GetResult() }
    } finally { $proc.Dispose() }
}

$missing = Invoke-Setup
if ($missing.Exit -eq 0 -or $missing.Text -notlike '*no VS Code profile found*' -or (Get-ChildItem -LiteralPath $profileDir -Force)) {
    throw "Unexpected setup on an empty profile: $($missing.Text)"
}
$channels = @('.vscode','.vscode-insiders')
foreach ($channel in $channels) { [IO.Directory]::CreateDirectory((Join-Path $profileDir $channel)) | Out-Null }
$bad = Invoke-Setup -Options @('--unexpected')
if ($bad.Exit -eq 0 -or $bad.Text -notlike '*usage:*' -or (Test-Path -LiteralPath (Join-Path $profileDir '.vscode/extensions'))) {
    throw 'Invalid flags were not rejected before writing'
}
$extensionRoot = Join-Path $PSScriptRoot '../editors/vscode'
$manifest = Get-Content -LiteralPath (Join-Path $extensionRoot 'package.json') -Raw | ConvertFrom-Json
$folder = "$($manifest.publisher).$($manifest.name)-$($manifest.version)"
$assets = @('package.json','extension.js','language-configuration.json','syntaxes/vibe.tmLanguage.json')

function Assert-Assets {
    foreach ($channel in $channels) {
        $dest = Join-Path $profileDir "$channel/extensions/$folder"
        foreach ($asset in $assets) {
            $reference = [IO.File]::ReadAllText((Join-Path $extensionRoot $asset)).Replace(([string][char]13 + [char]10), [string][char]10)
            $actual = [IO.File]::ReadAllText((Join-Path $dest $asset))
            if ($actual -cne $reference) { throw "Bundled asset did not round-trip: $channel/$asset" }
        }
        if (Get-ChildItem -LiteralPath $dest -Recurse -Filter '*.azravibe-*') { throw 'Editor setup left a temporary file' }
    }
}

$result = Invoke-Setup
if ($result.Exit -ne 0 -or $result.Text -notlike '*Restart VS Code*') { throw "Setup failed: $($result.Text)" }
Assert-Assets
if (Test-Path -LiteralPath (Join-Path $profileDir '.vscode-oss')) { throw 'Setup created an unconfigured profile' }
$extension = Join-Path $profileDir ".vscode/extensions/$folder/extension.js"
[IO.File]::WriteAllText($extension,'stale file')
$again = Invoke-Setup
if ($again.Exit -ne 0) { throw "Repeat setup failed: $($again.Text)" }
Assert-Assets
'PASS offline setup-vscode in two isolated Unicode profiles, with exact assets and safe reinstall'
