param(
    [Parameter(Mandatory)][string]$NativeAzra,
    [string]$BaselineAzra = 'target/release/azra.exe',
    [ValidateRange(3,25)][int]$Trials = 7,
    [string]$Workload = '*'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
function Resolve-Exe([string]$Path) {
    if (-not [IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $repo $Path }
    (Resolve-Path -LiteralPath $Path).Path
}
$native = Resolve-Exe $NativeAzra
$baseline = Resolve-Exe $BaselineAzra
$stage = Join-Path $repo ("target/bench-cli-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
Push-Location $stage
try {
    @('set total to 0') + (1..400 | ForEach-Object { 'add 1 to total' }) + @('say total') |
        Set-Content -Encoding ascii -LiteralPath compile.vibe
    @'
set i to 0
set sum to 0
while i less_than 40000 :
    set sum to sum + i
    add 1 to i
say sum
'@ | Set-Content -Encoding ascii -LiteralPath loop.vibe
    @'
define inc with n:
    give back n + 1
set i to 0
while i less_than 12000 :
    set i to inc with i
say i
'@ | Set-Content -Encoding ascii -LiteralPath calls.vibe

    function Sample([string]$Exe, [string[]]$CliArgs, [string]$Expected) {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $result = & $Exe @CliArgs
        $watch.Stop()
        if ($LASTEXITCODE -ne 0) { throw "$Exe $CliArgs exited $LASTEXITCODE" }
        $output = ($result -join "`n").Trim()
        if ($Expected -and $output -cne $Expected) { throw "Expected $Expected, got $output from $Exe $CliArgs" }
        if ($CliArgs[0] -eq '--version' -and $output -notmatch '\d+\.\d+\.\d+') { throw "Missing version: $output" }
        $watch.Elapsed.TotalMilliseconds
    }

    $cases = @(
        @{ Name='Startup (--version)'; Cli=@('--version'); Want='' },
        @{ Name='Compile check (400 statements)'; Cli=@('check','compile.vibe'); Want='' },
        @{ Name='Run (arithmetic loop)'; Cli=@('run','loop.vibe'); Want='799980000' },
        @{ Name='Run (function calls)'; Cli=@('run','calls.vibe'); Want='12000' }
    )
    $cases = @($cases | Where-Object { $_.Name -like $Workload })
    if (-not $cases) { throw "No workload matches $Workload" }
    foreach ($exe in @($native, $baseline)) { $null = Sample $exe @('run','compile.vibe') '400' }
    $rows = foreach ($case in $cases) {
        $null = Sample $native $case.Cli $case.Want
        $null = Sample $baseline $case.Cli $case.Want
        $a = @()
        $b = @()
        for ($i = 0; $i -lt $Trials; $i++) {
            if ($i % 2 -eq 0) {
                $a += Sample $native $case.Cli $case.Want
                $b += Sample $baseline $case.Cli $case.Want
            } else {
                $b += Sample $baseline $case.Cli $case.Want
                $a += Sample $native $case.Cli $case.Want
            }
        }
        $mid = [int][Math]::Floor($Trials / 2)
        $n = ($a | Sort-Object)[$mid]
        $r = ($b | Sort-Object)[$mid]
        [pscustomobject]@{
            Workload=$case.Name
            NativeMs=[Math]::Round($n,2)
            BaselineMs=[Math]::Round($r,2)
            Ratio=[Math]::Round($n/$r,2)
        }
    }
    $rows
} finally {
    Pop-Location
}
