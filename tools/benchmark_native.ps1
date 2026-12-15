param(
    [Parameter(Mandatory)][string]$NativeAzra,
    [ValidateRange(100000,100000000)][int]$Iterations = 10000000,
    [ValidateRange(3,25)][int]$Trials = 7
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not [IO.Path]::IsPathRooted($NativeAzra)) { $NativeAzra = Join-Path $repo $NativeAzra }
$NativeAzra = (Resolve-Path -LiteralPath $NativeAzra).Path
$rustc = (Get-Command rustc -ErrorAction Stop).Source
$stage = Join-Path $repo ("target/bench-native-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
Push-Location $stage
try {
    @"
set x to 1
set i to 0
while i less_than $Iterations :
    set x to x * 17
    add 3 to x
    set x to x modulo 1000003
    add 1 to i
say x
"@ | Set-Content -Encoding ascii -LiteralPath work.vibe
    @"
fn main() {
    let limit = std::hint::black_box($($Iterations)i64);
    let mut x = std::hint::black_box(1i64);
    for _ in 0..limit {
        x = (x * 17 + 3) % 1_000_003;
    }
    println!("{}", std::hint::black_box(x));
}
"@ | Set-Content -Encoding ascii -LiteralPath work.rs
    & $rustc -O work.rs -o bench-rust.exe
    if ($LASTEXITCODE -ne 0) { throw 'Rust did not compile the comparison workload' }
    & $NativeAzra build work.vibe --out bench-azra.exe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath bench-azra.exe)) {
        throw 'Azravibe did not compile the comparison workload'
    }
    $expected = ((& .\bench-rust.exe) -join '').Trim()
    if ($LASTEXITCODE -ne 0 -or $expected -notmatch '^[0-9]+$') { throw 'Rust output was invalid' }
    $actual = ((& .\bench-azra.exe) -join '').Trim()
    if ($LASTEXITCODE -ne 0 -or $actual -ne $expected) {
        throw "Results differ: Azravibe '$actual', Rust '$expected'"
    }
    function Timed([string]$exe) {
        $watch = [diagnostics.stopwatch]::StartNew()
        $null = & $exe
        $watch.Stop()
        if ($LASTEXITCODE -ne 0) { throw "$exe failed during a timing run" }
        $watch.Elapsed.TotalMilliseconds
    }
    $azra = @()
    $rust = @()
    for ($i = 0; $i -lt $Trials; $i++) {
        if ($i % 2 -eq 0) {
            $azra += Timed '.\bench-azra.exe'
            $rust += Timed '.\bench-rust.exe'
        } else {
            $rust += Timed '.\bench-rust.exe'
            $azra += Timed '.\bench-azra.exe'
        }
    }
    $mid = [int][math]::Floor($Trials / 2)
    $a = ($azra | Sort-Object)[$mid]
    $r = ($rust | Sort-Object)[$mid]
    "Checksum $actual; $Iterations iterations, $Trials trials per executable"
    "Median including process startup: Azravibe {0:N2} ms, Rust -O {1:N2} ms ({2:N2}x)" -f $a,$r,($a/$r)
} finally { Pop-Location }
