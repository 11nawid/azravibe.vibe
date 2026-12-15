param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$Compiler = (Resolve-Path -LiteralPath $Compiler).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe project init ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null

function New-Fixture([string]$Name) {
    $dir = Join-Path $root $Name
    New-Item -ItemType Directory -Path $dir | Out-Null
    $dir
}
function Invoke-Project([string]$Directory,[string[]]$Arguments) {
    Push-Location -LiteralPath $Directory
    try {
        $out = & $Compiler @Arguments
        [pscustomobject]@{ Exit = $LASTEXITCODE; Text = ($out -join "\n").Trim() }
    } finally { Pop-Location }
}
function Require([bool]$Condition,[string]$Label) {
    if (-not $Condition) { throw "$Label failed" }
    "PASS $Label"
}
function Test-Manifest([string]$Directory,[string]$Name) {
    $file = Join-Path $Directory 'azra.toml'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return $false }
    $body = [IO.File]::ReadAllText($file)
    $expected = @('[package]', ('name = "' + $Name + '"'), 'version = "0.1.0"', 'description = ""', 'entry = "main.vibe"', '') -join ([string][char]10)
    return $body -ceq $expected
}
$fresh = New-Fixture 'new project'
$run = Invoke-Project $fresh @('init','Hello_1')
Require ($run.Exit -eq 0 -and (Test-Manifest $fresh 'Hello_1')) 'new manifest matches Azravibe package format'
$run = Invoke-Project $fresh @('run','main.vibe')
Require ($run.Exit -eq 0 -and $run.Text -ceq 'Hello from Azravibe!') 'generated main runs'
$run = Invoke-Project $fresh @('build','main.vibe','--out','hello.exe')
Require ($run.Exit -eq 0) 'generated main builds as a standalone executable'
$out = & (Join-Path $fresh 'hello.exe')
Require ($LASTEXITCODE -eq 0 -and ($out -join '').Trim() -ceq 'Hello from Azravibe!') 'standalone example runs'
$before = (Get-FileHash -LiteralPath (Join-Path $fresh 'main.vibe')).Hash
$run = Invoke-Project $fresh @('init','different')
Require ($run.Exit -ne 0 -and $run.Text -like '*already exists*' -and (Test-Manifest $fresh 'Hello_1') -and $before -eq (Get-FileHash -LiteralPath (Join-Path $fresh 'main.vibe')).Hash) 'repeat init does not overwrite'
$existing = New-Fixture 'existing source'
$custom = Join-Path $existing 'main.vibe'
[IO.File]::WriteAllText($custom, 'say "my original source"')
$before = (Get-FileHash -LiteralPath $custom).Hash
$run = Invoke-Project $existing @('pkg','init')
Require ($run.Exit -eq 0 -and (Test-Manifest $existing 'my-azra-project') -and $before -eq (Get-FileHash -LiteralPath $custom).Hash) 'pkg init alias and default name preserve existing source'
$invalid = New-Fixture 'invalid name'
$run = Invoke-Project $invalid @('pkg','init','../bad')
Require ($run.Exit -ne 0 -and ($run.Text -like '*project name*') -and @(Get-ChildItem -LiteralPath $invalid -Force).Count -eq 0) 'invalid name writes no files'
$run = Invoke-Project $invalid @('pkg','init','ok','extra')
Require ($run.Exit -ne 0 -and ($run.Text -like '*usage*') -and @(Get-ChildItem -LiteralPath $invalid -Force).Count -eq 0) 'extra arguments write no files'
$collision = New-Fixture 'colliding source path'
New-Item -ItemType Directory -Path (Join-Path $collision 'main.vibe') | Out-Null
$run = Invoke-Project $collision @('init','valid')
Require ($run.Exit -ne 0 -and (Test-Path -LiteralPath (Join-Path $collision 'main.vibe') -PathType Container) -and -not (Test-Path -LiteralPath (Join-Path $collision 'azra.toml'))) 'source directory collision is reported safely'
"Native project initialization passed: $root"
