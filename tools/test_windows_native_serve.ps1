param([Parameter(Mandatory)][string]$Compiler)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$exe = (Resolve-Path -LiteralPath $Compiler).Path
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Azravibe serve ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$app = Join-Path $stage 'server fixture.vibe'
$source = @'
use "std/http"
set visits to 0
when http request with req:
    if req.path equals "/health":
        add 1 to visits
        set status to empty map
        set key "visits" of status to visits
        set key "token" of status to query_param with req, "token"
        send_json with req, 200, status
    otherwise if req.path equals "/echo" and req.method equals "POST":
        send_text with req, 201, req.body
    otherwise if req.path equals "/fail":
        error "test handler failure"
'@
[IO.File]::WriteAllText($app,$source)
$out = & $exe serve $app --port -1
if ($LASTEXITCODE -ne 2 -or ($out -join ' ') -notmatch 'requires a number') { throw 'Invalid port was not rejected' }
$info = [Diagnostics.ProcessStartInfo]::new($exe)
$info.WorkingDirectory = $stage
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.RedirectStandardError = $true
$info.Environment['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
foreach ($arg in @('serve',$app,'--port=0')) { $info.ArgumentList.Add($arg) }
$proc = [Diagnostics.Process]::Start($info)
$http = [Net.Http.HttpClient]::new()
$http.Timeout = [TimeSpan]::FromSeconds(8)
try {
    $ready = $proc.StandardOutput.ReadLineAsync()
    if (-not $ready.Wait(20000)) { throw 'The server never announced its port' }
    $line = $ready.Result
    if ($line -notmatch '^Azravibe listening at (http://127\.0\.0\.1:\d+/)$') {
        throw "Unexpected startup: $line"
    }
    $base = $Matches[1]
    $one = $http.GetAsync($base+'health?token=ready').GetAwaiter().GetResult()
    $body = $one.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    if ([int]$one.StatusCode -ne 200 -or $body.visits -ne 1 -or $body.token -cne 'ready' -or
        $one.Content.Headers.ContentType.MediaType -ne 'application/json') { throw "First request failed: $($one.StatusCode), $($one.Content.Headers.ContentType), $($body | ConvertTo-Json -Compress)" }

    $sample = 'caf' + [char]0xE9 + ' ' + [char]::ConvertFromUtf32(0x1F642)
    $payload = [Net.Http.StringContent]::new($sample, [Text.Encoding]::UTF8, 'text/plain')
    $echo = $http.PostAsync($base+'echo',$payload).GetAwaiter().GetResult()
    $body = $echo.Content.ReadAsStringAsync().GetAwaiter().GetResult()
    if ([int]$echo.StatusCode -ne 201 -or $body -cne $sample -or
        $echo.Content.Headers.ContentLength -ne [Text.Encoding]::UTF8.GetByteCount($sample)) { throw "Text POST did not round-trip: $body" }

    $missing = $http.GetAsync($base+'missing').GetAwaiter().GetResult()
    if ([int]$missing.StatusCode -ne 404) { throw 'Unanswered request did not return 404' }
    $bad = $http.GetAsync($base+'fail').GetAwaiter().GetResult()
    if ([int]$bad.StatusCode -ne 500) { throw 'Handler failure did not return 500' }
    $two = $http.GetAsync($base+'health?token=next').GetAwaiter().GetResult()
    $body = $two.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    if ([int]$two.StatusCode -ne 200 -or $body.visits -ne 2 -or $body.token -cne 'next') { throw 'Server did not preserve state or recover from the prior error' }
    $wrongHost = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get, $base+'health')
    $wrongHost.Headers.Host = 'example.invalid'
    $rejected = $http.SendAsync($wrongHost).GetAwaiter().GetResult()
    if ([int]$rejected.StatusCode -ne 400) { throw 'The listener accepted a nonlocal Host header' }

    $wrongOrigin = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, $base+'echo')
    $wrongOrigin.Headers.Add('Origin','https://example.invalid')
    $wrongOrigin.Content = [Net.Http.StringContent]::new('test')
    $rejected = $http.SendAsync($wrongOrigin).GetAwaiter().GetResult()
    if ([int]$rejected.StatusCode -ne 400) { throw 'The listener accepted a nonlocal Origin' }
    'PASS loopback serve: GET, UTF-8 POST, state, handler errors, and local-only request checks'
} finally {
    $http.Dispose()
    if (-not $proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    $proc.Dispose()
}
exit 0
