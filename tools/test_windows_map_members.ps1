param([Parameter(Mandatory)][string]$Compiler, [string]$Reference)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
if ($Reference) { $Reference = (Resolve-Path -LiteralPath $Reference).Path }
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe map members ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$source = Join-Path $stage 'request properties.vibe'
$app = @'
use "std/http"
set metadata to empty map
set key "request_id" of metadata to 42
set key "optional" of metadata to null
set req to empty map
set key "method" of req to "GET"
set key "path" of req to "/health"
set key "query" of req to "q=apple&limit=5"
set key "headers" of req to "X-Test: Azravibe\nAccept: text/plain"
set key "meta" of req to metadata
if req.path equals "/health" and req.method equals "GET":
    say req.path, req.meta.request_id
set req.meta.request_id to 7
add 5 to req.meta.request_id
multiply req.meta.request_id by 2
subtract 4 from req.meta.request_id
divide req.meta.request_id by 2
say req.meta.request_id
say header with req, "x-test"
say query_param with req, "limit"
say req.meta.optional
say req.path.
try:
    say req.missing
if error as problem:
    if problem contains "map has no key":
        say "missing key caught"
'@
$app = $app.Replace([string][char]13,'')
[IO.File]::WriteAllText($source,$app)
$expected = '/health 42|10|Azravibe|5|null|/health|missing key caught'
function Assert-Output($Lines, [int]$ExitCode, [string]$Label) {
    if ($ExitCode -ne 0 -or ($Lines -join '|') -cne $expected) {
        throw "$Label failed: exit=$ExitCode output=$($Lines -join '|')"
    }
    "PASS $Label"
}
if ($Reference) {
    $referenceApp = $app.Replace(
        "set req.meta.request_id to 7" + [char]10 +
        "add 5 to req.meta.request_id" + [char]10 +
        "multiply req.meta.request_id by 2" + [char]10 +
        "subtract 4 from req.meta.request_id" + [char]10 +
        "divide req.meta.request_id by 2",
        'set key "request_id" of metadata to 10')
    $referenceSource = Join-Path $stage 'reference.vibe'
    [IO.File]::WriteAllText($referenceSource, $referenceApp)
    $out = & $Reference run $referenceSource
    Assert-Output $out $LASTEXITCODE 'Rust reference dot access and HTTP helpers'
}
Push-Location $stage
try {
    $out = & $compilerPath check $source
    if ($LASTEXITCODE -ne 0) { throw "check failed: $out" }
    $out = & $compilerPath run $source
    Assert-Output $out $LASTEXITCODE 'self-hosted dot access and bundled HTTP helpers'
    $binary = Join-Path $stage 'request properties.exe'
    $out = & $compilerPath build $source --out $binary
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $binary)) { throw "build failed: $out" }
    $out = & $binary
    Assert-Output $out $LASTEXITCODE 'standalone dot access and HTTP helpers'
} finally {
    Pop-Location
}
exit 0
