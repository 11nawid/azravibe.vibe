param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Compiler).Path
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe browser GUI ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$app = Join-Path $stage 'GUI example.vibe'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../examples/gui.vibe') -Destination $app
$info = [Diagnostics.ProcessStartInfo]::new($exe)
$info.WorkingDirectory = $stage
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.Environment['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
foreach ($arg in @('gui', $app, '--no-open', '--port=0')) { $info.ArgumentList.Add($arg) }
$proc = [Diagnostics.Process]::Start($info)
$http = [Net.Http.HttpClient]::new()
$http.Timeout = [TimeSpan]::FromSeconds(8)
try {
    $ready = $proc.StandardOutput.ReadLineAsync()
    if (-not $ready.Wait(20000)) { throw 'The GUI never announced its port' }
    if ($ready.Result -notmatch '^Azravibe listening at (http://127\.0\.0\.1:\d+/)$') {
        throw "Unexpected startup: $($ready.Result)"
    }
    $base = $Matches[1]
    $one = $http.GetAsync($base).GetAwaiter().GetResult()
    $body = $one.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    if ([int]$one.StatusCode -ne 200 -or $one.Content.Headers.ContentType.MediaType -ne 'text/html' -or
        !$body.Contains('<table>') -or !$body.Contains('<form method="get" action="/greet">') -or
        !$body.Contains('<input name="name">') -or !$body.Contains('href="/api"') -or
        !$body.Contains('<style>body{font-family:')) { throw "Home page failed: $($one.StatusCode) $body" }
    $greet = $http.GetStringAsync($base+'greet?name=Nawid').GetAwaiter().GetResult()
    if (!$greet.Contains('<h1>Hello, Nawid!</h1>')) { throw "Greeting failed: $greet" }
    $api = $http.GetStringAsync($base+'api').GetAwaiter().GetResult()
    if ($api -cne 'Azravibe GUI API is alive') { throw "API failed: $api" }
    $missing = $http.GetAsync($base+'missing').GetAwaiter().GetResult()
    if ([int]$missing.StatusCode -ne 404) { throw 'Unknown route did not return 404' }
    'PASS browser GUI: shipped example renders its home page, form, greeting, API and 404 without external modules'
} catch {
    if ($proc.HasExited) {
        throw "GUI exited ($($proc.ExitCode)): $($proc.StandardOutput.ReadToEnd()) $($proc.StandardError.ReadToEnd()); $_"
    }
    throw
} finally {
    $http.Dispose()
    if (-not $proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    $proc.Dispose()
    Remove-Item -LiteralPath $app -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $stage -ErrorAction SilentlyContinue
}
