# Regression tests for the native VM's JSON parser and serializer.
param([Parameter(Mandatory = $true)][string]$Native)

$ErrorActionPreference = 'Stop'
$Native = (Resolve-Path -LiteralPath $Native).Path
$stage = Join-Path ([IO.Path]::GetTempPath()) ('azravibe-json-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($stage) | Out-Null

function Assert-JsonRoundTrip([string]$Label, [string]$InputJson, [string]$Expected, [switch]$ExpectError) {
    [IO.File]::WriteAllText((Join-Path $stage 'input.json'), $InputJson)
    $info = [Diagnostics.ProcessStartInfo]::new($Native)
    $info.WorkingDirectory = $stage
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $null = $info.ArgumentList.Add('run')
    $null = $info.ArgumentList.Add('json.vibe')
    $p = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $p.StandardOutput.ReadToEndAsync()
        $stderr = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(15000)) {
            $p.Kill()
            $p.WaitForExit()
            throw "Native JSON timed out: $Label"
        }
        $out = $stdout.GetAwaiter().GetResult().TrimEnd("`r", "`n")
        $err = $stderr.GetAwaiter().GetResult()
        if ($ExpectError) {
            if ($p.ExitCode -le 0 -or ($out + $err) -notlike "*runtime error: invalid or unsupported JSON*") {
                throw "Native JSON $Label should fail normally (exit $($p.ExitCode)). $out $err"
            }
        } elseif ($p.ExitCode -ne 0 -or $out -cne $Expected) {
            throw "Native JSON $Label failed (exit $($p.ExitCode)). Expected '$Expected', got '$out'. $err"
        }
        Write-Host "PASS $Label"
    }
    finally {
        $p.Dispose()
    }
}

try {
    [IO.File]::WriteAllText((Join-Path $stage 'json.vibe'), 'say to json parse json read file "input.json"')
    Assert-JsonRoundTrip 'nested containers' ' {"values":[3,{"label":"tea","ready":true,"private":false,"extra":null},[],{}]} ' '{"values":[3,{"label":"tea","ready":true,"private":false,"extra":null},[],{}]}'
    Assert-JsonRoundTrip 'empty string' '""' '""'
    Assert-JsonRoundTrip 'negative zero' '-0' '0'
    Assert-JsonRoundTrip 'minimum integer' '-9223372036854775808' '-9223372036854775808'
    Assert-JsonRoundTrip 'maximum integer' '9223372036854775807' '9223372036854775807'
    Assert-JsonRoundTrip 'duplicate keys' '{"label":"tea","label":"coffee"}' '{"label":"coffee"}'
    Assert-JsonRoundTrip 'escaped text' '{"a\n":"\"\\\/\b\f\n\r\t"}' '{"a\u000a":"\"\\/\u0008\u000c\u000a\u000d\u0009"}'
    Assert-JsonRoundTrip 'escaped unicode' '"caf\u00e9 \uD83D\uDE03 \u4E2D"' ('"caf' + [char]0xe9 + ' ' + [char]::ConvertFromUtf32(0x1f603) + ' ' + [char]0x4e2d + '"')
    $wide = '[' + ((1..80) -join ',') + ']'
    Assert-JsonRoundTrip 'array growth' $wide $wide
    $wideMap = '{' + ((1..80 | ForEach-Object { '"' + $_ + '":' + $_ }) -join ',') + '}'
    Assert-JsonRoundTrip 'object growth' $wideMap $wideMap
    $deep = ('[' * 70) + '{"x":1}' + (']' * 70)
    Assert-JsonRoundTrip 'deep nesting' $deep $deep
    Assert-JsonRoundTrip 'literal null' 'null' 'null'
    Assert-JsonRoundTrip 'fractional and exponent numbers' '[1.25,-0.5,2e3,1e-3]' '[1.25,-0.5,2000,0.001]'
    Assert-JsonRoundTrip 'mixed numeric object' '{"rate":0.125,"large":9223372036854775807}' '{"rate":0.125,"large":9223372036854775807}'
    foreach ($bad in '01', '1.', '2e', '3e+', '00.5', '1e309', '-9223372036854775809', '9223372036854775808', 'nullx', '"open', '"\q"', '"\u0000"', '"\uD83D"', '[1,]', '{"x":}', '{"x":1,}', '{"x" 1}', '{"x":[]') {
        Assert-JsonRoundTrip "reject $bad" $bad '' -ExpectError
    }
}
finally {
    Get-ChildItem -LiteralPath $stage -File | Remove-Item -Force
    Remove-Item -LiteralPath $stage
}
