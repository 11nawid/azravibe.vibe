param([Parameter(Mandatory)][string]$Compiler, [switch]$DefaultTitle)
$ErrorActionPreference = 'Stop'
$compilerPath = (Resolve-Path -LiteralPath $Compiler).Path
function Assert-CliError([int]$Code, [string]$Text, [string[]]$Options) {
    $result = & $compilerPath gui-native @Options 2>&1
    if ($LASTEXITCODE -ne $Code -or ($result -join '\n') -notmatch [regex]::Escape($Text)) {
        throw "Expected exit $Code and '$Text', got $LASTEXITCODE and '$result'"
    }
}
Assert-CliError 2 'requires an app file' @()
Assert-CliError 2 'unknown option' @('--bad')
Assert-CliError 2 'unexpected argument' @('one.vibe','two.vibe')
Assert-CliError 1 'never-created.vibe' @('never-created.vibe')
'PASS gui-native rejects bad arguments and missing input'

if (-not ('AzravibeGuiProbe' -as [type])) {
    Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class AzravibeGuiProbe {
    public delegate bool EnumProc(IntPtr window, IntPtr state);
    [StructLayout(LayoutKind.Sequential)]
    public struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc callback, IntPtr state);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr window, StringBuilder text, int capacity);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string kind, string caption);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr window, uint msg, IntPtr w, StringBuilder text, uint flags, uint timeout, out IntPtr result);
    public static IntPtr Find(uint pid, string title) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((window, state) => {
            uint owner;
            GetWindowThreadProcessId(window, out owner);
            if (owner != pid) return true;
            var text = new StringBuilder(512);
            GetWindowText(window, text, text.Capacity);
            if (text.ToString() != title) return true;
            found = window;
            return false;
        }, IntPtr.Zero);
        return found;
    }
    public static void WriteControl(IntPtr window, string value) {
        var text = new StringBuilder(value);
        IntPtr result;
        if (SendMessageTimeout(window, 12, IntPtr.Zero, text, 2, 2000, out result) == IntPtr.Zero || result == IntPtr.Zero)
            throw new Exception("Could not write control text");
    }
    public static string ReadControl(IntPtr window) {
        var text = new StringBuilder(512);
        IntPtr result;
        if (SendMessageTimeout(window, 13, new IntPtr(text.Capacity), text, 2, 2000, out result) == IntPtr.Zero)
            throw new Exception("Could not read control text");
        return text.ToString();
    }
}
"@
}

$repo = Split-Path -Parent $PSScriptRoot
$stage = Join-Path $repo ('target/gui launcher ' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$app = Join-Path $stage 'app fixture.vibe'
$source = @'
use "std/nativegui"
set name to input with "こんにちは", 16, 12, 180, 24
set greet to button with "挨拶", 16, 46, 100, 28
set result to label with "待機中", 16, 84, 180, 24
when gui event with packet:
    if key "type" of packet equals 1 and key "id" of packet equals greet:
        set entered to get_text with name
        set_text with result, "Hello " + entered
        say key "text" of packet, entered
    if key "type" of packet equals 3:
        say key "id" of packet, key "text" of packet
'@
[IO.File]::WriteAllText($app,$source)
$title = 'Azravibe テスト 🙂'
$info = [Diagnostics.ProcessStartInfo]::new($compilerPath)
$info.WorkingDirectory = $stage
$info.UseShellExecute = $false
$info.CreateNoWindow = $true
$info.RedirectStandardOutput = $true
$info.StandardOutputEncoding = [Text.Encoding]::UTF8
$info.RedirectStandardError = $true
$info.Environment['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
if ($DefaultTitle) {
    $title = 'Azravibe App'
    $argsToRun = @('gui-native',$app,'--width','420','--height','280')
} else {
    $argsToRun = @('gui-native',$app,'--title',$title,'--width','420','--height','280')
}
foreach ($arg in $argsToRun) { $info.ArgumentList.Add($arg) }
$proc = [Diagnostics.Process]::Start($info)
try {
    $stdout = $proc.StandardOutput.ReadToEndAsync()
    $stderr = $proc.StandardError.ReadToEndAsync()
    $deadline = [DateTime]::UtcNow.AddSeconds(16)
    $window = [IntPtr]::Zero
    $edit = [IntPtr]::Zero
    $button = [IntPtr]::Zero
    $label = [IntPtr]::Zero
    do {
        if ($proc.HasExited) { throw "Launcher exited early: $($proc.ExitCode), $($stdout.Result), $($stderr.Result)" }
        $window = [AzravibeGuiProbe]::Find($proc.Id, $title)
        if ($window -ne [IntPtr]::Zero) {
            $button = [AzravibeGuiProbe]::FindWindowEx($window,[IntPtr]::Zero,'Button','挨拶')
            $label = [AzravibeGuiProbe]::FindWindowEx($window,[IntPtr]::Zero,'Static','待機中')
            $edit = [AzravibeGuiProbe]::FindWindowEx($window,[IntPtr]::Zero,'Edit','こんにちは')
        }
        if ($button -ne [IntPtr]::Zero -and $label -ne [IntPtr]::Zero -and $edit -ne [IntPtr]::Zero) { break }
        Start-Sleep -Milliseconds 30
    } while ([DateTime]::UtcNow -lt $deadline)
    if ($button -eq [IntPtr]::Zero -or $label -eq [IntPtr]::Zero -or $edit -eq [IntPtr]::Zero) { throw 'Requested window or controls did not appear' }
    $rect = New-Object AzravibeGuiProbe+Rect
    if (-not [AzravibeGuiProbe]::GetWindowRect($window,[ref]$rect)) { throw 'Could not read window size' }
    if (($rect.Right - $rect.Left) -ne 420 -or ($rect.Bottom - $rect.Top) -ne 280) {
        throw "Unexpected window dimensions: $($rect.Right - $rect.Left)x$($rect.Bottom - $rect.Top)"
    }
    $entered = 'سلام 日本 café 🙂'
    [AzravibeGuiProbe]::WriteControl($edit, $entered)
    if (-not [AzravibeGuiProbe]::PostMessage($button,0x00F5,[IntPtr]::Zero,[IntPtr]::Zero)) { throw 'Could not click the button' }
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    do {
        $labelText = [AzravibeGuiProbe]::ReadControl($label)
        if ($labelText -ceq ("Hello " + $entered)) { break }
        Start-Sleep -Milliseconds 20
    } while ([DateTime]::UtcNow -lt $deadline)
    if ($labelText -cne ("Hello " + $entered)) { throw "Click handler left incorrect label: $labelText" }
    if (-not [AzravibeGuiProbe]::PostMessage($window,16,[IntPtr]::Zero,[IntPtr]::Zero)) { throw 'Could not close the test window' }
    if (-not $proc.WaitForExit(6000)) { throw 'GUI process did not exit when its window closed' }
    $out = $stdout.GetAwaiter().GetResult().Trim() -split '\r?\n'
    if ($proc.ExitCode -ne 0 -or ($out -join '|') -cne ("挨拶 $entered|0 closed") -or $stderr.Result) {
        throw "Unexpected GUI output or status: $($proc.ExitCode); $out; $($stderr.Result)"
    }
    'PASS launched Win32 window with expected title and size, clicked button, round-tripped Unicode text, and closed cleanly'
} finally {
    if (-not $proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    $proc.Dispose()
}

exit 0
