param(
    [string]$Reference = 'target/release/azra.exe',
    [string]$Native = 'target/azra_next_windows.exe'
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repo = Split-Path -Parent $PSScriptRoot
function Get-Compiler($path) {
    if (-not [IO.Path]::IsPathRooted($path)) { $path = Join-Path $repo $path }
    (Resolve-Path -LiteralPath $path).Path
}
$Reference = Get-Compiler $Reference
$Native = Get-Compiler $Native
$stage = Join-Path $repo ('target/windows-compat-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
function Fixture($name, $lines) {
    [IO.File]::WriteAllText((Join-Path $stage $name), (($lines -join "\n") + "\n").Replace('\n', [string][char]10))
}
Fixture 'events.vibe' @('set count to 1','say "loaded"','when game starts:','    add 2 to count','','    say "start", count','when key "space" with payload:','    say "press", count, payload','    add 1 to count','when key space:','    say "after", count')
Fixture 'timers.vibe' @('set total to 0','when game starts:','    say "start"','after 1 seconds:','    add 1 to total','    say "once", total','every 1 seconds:','    add 10 to total','    say "repeat", total')
Fixture 'frame_order.vibe' @('when game updates:','    say "frame"','after 0.025 seconds:','    say "once"','every 0.025 seconds:','    say "repeat"')
Fixture 'bad_timer.vibe' @('every 0 seconds:','    say "unexpected"')
Fixture 'decimal_delta.vibe' @('when game updates with delta_time:','    say delta_time','    say delta_time * 60')
Fixture 'decimal_math.vibe' @('say 0.5','say -1.25','say 1.25 + 2','say 3.5 - 1.25','say 2.5 * 2','say 1 / 2','say 1.0 / 2','say 1.25 less_than 1.5','say 1.0 equals 1','set total to 1','add 0.25 to total','say total')
Fixture 'branch_chain.vibe' @('repeat with n from 1 to 4:','    if n equals 1:','        say "one"','    otherwise if n equals 2:','        say "two"','    otherwise if n equals 3:','        say "three"','    otherwise:','        say "default"','say "done"')
Fixture 'branch_signature.vibe' @('set signature to 0','repeat with n from 1 to 4:','    set digit to 0','    if n equals 1:','        set digit to 1','    otherwise if n equals 2:','        set digit to 2','    otherwise if n equals 3:','        set digit to 3','    otherwise:','        set digit to 4','    set signature to signature * 10 + digit','say signature')
Fixture 'hello.vibe' 'say "hello"'
Fixture 'control.vibe' @('set total to 0','repeat 4 times:', '    add 3 to total','say total')
Fixture 'hash_comments.vibe' @('say 42 # 999','say "literal # sign" # "ignored','say 17# 999','if true: # "not a string','    say 2')
Fixture 'note_comments.vibe' @('say 41 note: 999','say "literal note: text" note:"ignored','if true: note: "not a string','    say 3')
Fixture 'embedded_pagination.vibe' @('use "std/pagination"','set values to 10, 20, 30, 40','set pages to page_count with values, 2','set second to page_of with values, 2, 2','say pages, item 1 of second, item 2 of second')
Fixture 'list_contains.vibe' @('set values to 1, "tea", false','say values contains 1','say values contains true','say values contains "tea"','say values contains "1"','say values contains 4 equals false','say "tea" contains ""')
Fixture 'invalid_contains.vibe' 'say 4 contains "x"'
Fixture 'embedded_set.vibe' @('use "std/set"','set left to 1, 1, 2, 3','set right to 2, 4','set all_values to union with left, right','set common to intersection with left, right','set changes to symmetric_difference with left, right','say join all_values with ","','say join common with ","','say join changes with ","')
Fixture 'clear_collections.vibe' @('set items to 1, 2','set alias_items to items','clear alias_items','add 3 to items','say length of alias_items, item 1 of alias_items','set fields to empty map','set key "old" of fields to 4','set alias_fields to fields','clear alias_fields','set key "new" of fields to 5','say length of alias_fields, key "new" of alias_fields')
Fixture 'invalid_clear.vibe' @('set bad to 4','clear bad')
Fixture 'embedded_stack.vibe' @('use "std/stack"','set values to empty list','set values to push with values, 42','say peek with values','say pop with values','say size with values','say pop with values','set values to push with values, 7','set ignored_result to clear_stack with values','say size with values')
Fixture 'reverse_lists.vibe' @('set bag to 1, 2, 3','set linked to bag','reverse bag','say join linked with ","','add 4 to linked','reverse linked','say join bag with ","','set empty_bag to empty list','reverse empty_bag','say length of empty_bag','set singleton to empty list','add 9 to singleton','reverse singleton','say item 1 of singleton')
Fixture 'invalid_reverse.vibe' @('set bad to empty map','reverse bad')
Fixture 'ordered_strings.vibe' @('say "a" less_than "b"','say "z" greater_than "apple"','say "app" less_than "apple"','say "same" less_than "same"','say "same" greater_than= "same"','say "" less_than "a"','say "b" less_than "a"')
Fixture 'native_sort.vibe' @('set items to 4, -2, 8, 0, -2, 9, 1','set linked to items','sort items','say join linked with ","','set words to "app", "Apple", "z", "", "apple", "a"','sort words','say join words with "|"','set empty_items to empty list','sort empty_items','say length of empty_items','add 5 to empty_items','sort empty_items','say item 1 of empty_items')
Fixture 'larger_sort.vibe' @('set items to empty list','repeat with i from 257 to 1 by -1:','    add i to items','sort items','set mismatches to 0','repeat with i from 1 to 257:','    set actual to item i of items','    if actual not_equals i:','        add 1 to mismatches','say length of items, mismatches')
Fixture 'invalid_sort.vibe' @('set bag to 1, "two"','sort bag')
Fixture 'callback_collections.vibe' @('use "std/collections"','define doubled with value:','    give back value * 2','define positive with value:','    give back value greater_than 0','define sum_two with a, b:','    give back a + b','set values to -2, 0, 1, 3','set doubled_values to map_list with values, doubled','set positive_values to filter_list with doubled_values, positive','set total to reduce_list with positive_values, 0, sum_two','say join positive_values with ","','say total')
Fixture 'callback_wrong_arity.vibe' @('define twice with n:', '    give back n * 2','set handler to twice','say handler with 21','say handler with')
Fixture 'noncallable_map.vibe' @('define twice with n:', '    give back n * 2','set handler to twice','set ordinary_map to empty map','set key "__azra_callback" of ordinary_map to "twice"','say ordinary_map with 21')
Fixture 'remove_map_key.vibe' @('set fields to empty map','set key "first" of fields to 1','set key "middle" of fields to 2','set key "last" of fields to 3','set linked to fields','set target_key to "middle"','remove key target_key from linked','remove key "missing" from fields','set field_keys to keys of fields','say join field_keys with ","','say fields has key "middle"','set key "after" of linked to 4','set field_keys to keys of fields','say join field_keys with ","','say key "last" of linked')
Fixture 'invalid_remove_map_key.vibe' @('set fields to empty map','remove key 3 from fields')
Fixture 'remove_value.vibe' @('set items to 1, 2, 2, 3','set linked to items','remove 2 from linked','remove 7 from items','say join items with ","','set total to -3','remove 2 from total','say total','set letters to "a", "b", "a"','remove "a" from letters','say join letters with ","')
Fixture 'remove_index_range.vibe' @('set items to 1, 2','remove item 3 from items')
Fixture 'embedded_strings.vibe' @('use "std/string"','say repeat_text with "ab", 3','say pad_left with "cat", 5, "."','say pad_right with "cat", 5, "."','say ends_with with "hello", "lo"','say ends_with with "hello", "dog"','say starts_with_text with "hello", ""','say starts_with_text with "", ""','say starts_with_text with "", "he"','say starts_with_text with "hello", "he"','say starts_with_text with "hello", "lo"','say clean with "  hello  "')
Fixture 'invalid_prefix.vibe' 'say "hello" starts with 3'
Fixture 'try_in_function.vibe' @('define fetch with index:','    try:','        fail with "bad " + index','    if error as problem:','        give back problem','say fetch with 7','try:','    say fetch with','if error as problem:','    say "arity caught"')
Fixture 'nested_try.vibe' @('try:','    try:','        fail with "inner"','    if error as first:','        say first','        fail with "outer"','if error as second:','    say second','try:','    fail with ""','if error as blank:','    say "[" + blank + "]"')
Fixture 'try_control.vibe' @('repeat 2 times:','    try:','        skip next','    if error as unexpected:','        say "unexpected"','try:','    say "normal"','if error as unexpected:','    say "unexpected"','try:','    fail with "caught"','if error as problem:','    say problem')
Fixture 'try_return.vibe' @('define choose:','    try:','        give back 42','    if error as unexpected:','        say "unexpected"','say choose with','fail with "uncaught"')
Fixture 'try_unwind.vibe' @('define thrower with n:','    set temporary to 999','    fail with "failure " + n','define wrapper with n:','    give back thrower with n','set total to 5','try:','    say wrapper with 9','if error as problem:','    say problem, total','repeat 3 times:','    try:','        stop loop','    if error as unexpected:','        say "unexpected"','fail with "outside"')
Fixture 'try_missing_handler.vibe' @('try:','    say "not run"')
Fixture 'embedded_search.vibe' @('use "std/search"','set row to empty map','set key "title" of row to "Hello"','set key "body" of row to "Another HELLO"','set rows to empty list','add row to rows','set fields to "title", "body"','set hits to search with rows, fields, "heLLo"','say score with row, fields, "hello"','say length of hits','say highlight with "Hello world", "WORLD"','say highlight with "Hello world", "missing"')
Fixture 'embedded_json.vibe' @('use "std/json"','say is_json with "null"','say is_json with "[1,]"','say decode with "null"','set values to 1, 2','say encode with values')
Fixture 'embedded_validate.vibe' @('use "std/validate"','say required with null','say required with "hello"','say min_length with "hello", 5','say is_number with "36"','say is_number with "no"','set rules to empty map','set key "email" of rules to is_email','set row to empty map','set key "email" of row to "hello@example.test"','say validate_row with row, rules','set key "email" of row to "missing-at-sign"','try:','    say validate_row with row, rules','if error as issue:','    say issue')
Fixture 'interpolated_strings.vibe' @('set person to empty map','set key "name" of person to "Nawid"','set n to 7','say "Hello { person.name } #{n}"','say "\{raw\} {n} \{n\}"','set rendered to "{n}"','say length of rendered')
Fixture 'unterminated_interpolation.vibe' 'say "missing {value"'
Fixture 'invalid_interpolation.vibe' 'say "bad {value + 1}"'
[IO.File]::WriteAllText((Join-Path $stage 'translations.json'), '{"en":{"greet":"Hello"}}')
Fixture 'embedded_templates.vibe' @('use "std/template"','use "std/i18n"','set values to empty map','set key "name" of values to "Nawid"','say render with "Hello \{\{name\}\}!", values','say partial with "before \{\{#piece\}\}inside\{\{/piece\}\} after", "piece", "piece"','set catalog to load with "translations.json"','set catalog to add_translation with catalog, "ja", "greet", "Konnichiwa"','say translate with catalog, "en", "greet", "fallback"','say translate with catalog, "ja", "greet", "fallback"','say translate with catalog, "de", "greet", "fallback"','set langs to languages with catalog','say join langs with ","')
Fixture 'invalid_join.vibe' @('set values to 1, 2', 'say join values with 3')
Fixture 'embedded_priority.vibe' @('use "std/priority"','set jobs to empty list','set jobs to enqueue with jobs, "low", 1','set jobs to enqueue with jobs, "first", 12','set jobs to enqueue with jobs, "second", 12','say highest with jobs','say dequeue with jobs','say dequeue with jobs','say dequeue with jobs','say dequeue with jobs')
Fixture 'signed.vibe' 'say -7 modulo 3'
Fixture 'helper.vibe' @('define double with n:', '    give back n * 2')
Fixture 'module.vibe' @('use "helper.vibe"','set answer to double with 21','say answer')
Fixture 'io.vibe' @('set output to "result.txt"','write "payload" to file output','set data to read file output','say data')
Fixture 'invalid.vibe' 'set x to'
Fixture 'assignment.vibe' @('set xs to 1, 2','set item 2 of xs to 7','set m to empty map','set key "x" of m to 9','say item 2 of xs, key "x" of m')
Fixture 'functions.vibe' @('define combine with left, right:', '    set local_sum to left + right', '    give back local_sum', 'set answer to combine with 15, 27', 'say answer')
Fixture 'remove.vibe' @('set items to "first", "middle", "last"', 'remove item 2 from items', 'say length of items, item 2 of items')
Fixture 'json_scalar.vibe' 'say parse json "3"'
Fixture 'json_list.vibe' @('set values to parse json "[3,4]"', 'say item 1 of values, item 2 of values')
Fixture 'json_map.vibe' @('set entry to parse json read file "map.json"', 'say key "label" of entry')
[IO.File]::WriteAllText((Join-Path $stage 'map.json'), '{"label":"tea"}')
Fixture 'json_nested.vibe' @('set tree to parse json read file "nested.json"', 'set values to key "values" of tree', 'set entry to item 2 of values', 'say item 1 of values, key "label" of entry')
Fixture 'unicode_length.vibe' @("set word to `"caf$([char]0xE9)`"", 'say length of word')
Fixture 'unicode_output.vibe' "say `"caf$([char]0xE9)`""
[IO.File]::WriteAllText((Join-Path $stage 'nested.json'), '{"values":[3,{"label":"tea"}]}')
function Run-Case([string]$exe, [string[]]$argv, [string]$workingDirectory = $stage) {
    $info = [Diagnostics.ProcessStartInfo]::new($exe)
    $info.WorkingDirectory = $workingDirectory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $info.StandardErrorEncoding = [Text.Encoding]::UTF8
    foreach ($arg in $argv) { $info.ArgumentList.Add($arg) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $stdout = $proc.StandardOutput.ReadToEndAsync()
        $stderr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(15000)) {
            $proc.Kill($true)
            $proc.WaitForExit()
            return [pscustomobject]@{ Exit = -1; Text = 'timed out after 15 seconds'; TimedOut = $true }
        }
        $text = ($stdout.GetAwaiter().GetResult() + $stderr.GetAwaiter().GetResult()).TrimEnd([char]13,[char]10)
        [pscustomobject]@{ Exit = $proc.ExitCode; Text = $text; TimedOut = $false }
    } finally { $proc.Dispose() }
}
$script:passed = 0
$script:failed = 0
function Result($label, $pass, $detail) {
    if ($pass) { $script:passed++; Write-Output "PASS $label"; return }
    $script:failed++
    Write-Output "FAIL $label : $detail"
}
Push-Location $stage
try {
    foreach ($case in @(@('hello','hello'),@('control','12'),@('signed','2'),@('hash_comments',("42`nliteral # sign`n17`n2")),@('note_comments',("41`nliteral note: text`n3")),@('list_contains',("true`nfalse`ntrue`nfalse`ntrue`ntrue")),@('embedded_pagination','2 30 40'),@('embedded_set',("1,2,3,4`n2`n1,3,4")),@('clear_collections',("1 3`n1 5")),@('embedded_stack',("42`n42`n0`nnull`n0")),@('reverse_lists',("3,2,1`n4,1,2,3`n0`n9")),@('ordered_strings',("true`ntrue`ntrue`nfalse`ntrue`ntrue`nfalse")),@('native_sort',("-2,-2,0,1,4,8,9`n|Apple|a|app|apple|z`n0`n5")),@('larger_sort','257 0'),@('callback_collections',("2,6`n8")),@('remove_map_key',("first,last`nfalse`nfirst,last,after`n3")),@('remove_value',("1,2,3`n-5`nb,a")),@('embedded_strings',("ababab`n..cat`ncat..`ntrue`nfalse`ntrue`ntrue`nfalse`ntrue`nfalse`nhello")),@('try_in_function',("bad 7`narity caught")),@('nested_try',("inner`nouter`n[]")),@('try_control',("normal`ncaught")),@('embedded_search',("2`n1`ntrue`nfalse")),@('embedded_json',("true`nfalse`nnull`n[1,2]")),@('embedded_validate',("false`ntrue`ntrue`ntrue`nfalse`ntrue`nvalidation failed for email")),@('interpolated_strings',("Hello Nawid #7`n{raw} 7 {n}`n1")),@('embedded_templates',("Hello Nawid!`ninside`nHello`nKonnichiwa`nfallback`nen,ja")),@('embedded_priority',("first`nfirst`nsecond`nlow`nnull")),@('module','42'),@('io','payload'),@('assignment','7 9'),@('functions','42'),@('remove','2 last'),@('json_scalar','3'),@('unicode_output',("caf$([char]0xE9)")),@('json_list','3 4'),@('json_map','tea'),@('json_nested','3 tea'),@('unicode_length','4'))) {
        $file = $case[0] + '.vibe'
        $a = Run-Case $Reference @('check',$file)
        $b = Run-Case $Native @('check',$file)
        Result "check $file" ($a.Exit -eq 0 -and $b.Exit -eq 0) "Rust=$($a.Exit) ($($a.Text)); native=$($b.Exit) ($($b.Text))"
        $a = Run-Case $Reference @('run',$file)
        if ($file -eq 'io.vibe' -and (Test-Path -LiteralPath 'result.txt' -PathType Leaf)) {
            Move-Item -LiteralPath 'result.txt' -Destination 'rust-result.txt'
        }
        $b = Run-Case $Native @('run',$file)
        if ($file -eq 'io.vibe') {
            foreach ($artifact in @('rust-result.txt','result.txt')) {
                $ok = (Test-Path -LiteralPath $artifact -PathType Leaf) -and ([IO.File]::ReadAllText((Join-Path $stage $artifact)) -ceq 'payload')
                Result "file write $artifact" $ok 'expected a fresh file containing payload'
            }
        }
        Result "run $file" ($a.Exit -eq 0 -and $b.Exit -eq 0 -and ($a.Text -replace '\r\n',[string][char]10) -ceq $case[1] -and ($b.Text -replace '\r\n',[string][char]10) -ceq $case[1]) "expected $($case[1]); Rust=$($a.Exit) ($($a.Text)); native=$($b.Exit) ($($b.Text))"
    }
    $events = @('run','events.vibe','--trigger',' KEY   space.','--trigger=key "space"')
    $left = Run-Case $Reference $events
    $right = Run-Case $Native $events
    $expected = @('loaded','start 3','press 3 null','after 4','press 4 null','after 5') -join "`n"
    Result 'startup and repeated event triggers match Rust' ($left.Exit -eq 0 -and $right.Exit -eq 0 -and ($left.Text -replace '
',"`n") -ceq $expected -and ($right.Text -replace '
',"`n") -ceq $expected) "Rust=$($left.Exit) ($($left.Text)); native=$($right.Exit) ($($right.Text))"
    $directArgs = @('events.vibe','--trigger',' KEY   space.','--trigger=key "space"')
    $legacyDirect = Run-Case $Reference $directArgs
    $nativeDirect = Run-Case $Native $directArgs
    Result 'direct .vibe invocation dispatches the same events as Rust' ($legacyDirect.Exit -eq 0 -and $nativeDirect.Exit -eq 0 -and ($legacyDirect.Text -replace '\r\n', "`n") -ceq $expected -and ($nativeDirect.Text -replace '\r\n', "`n") -ceq $expected) "Rust=$($legacyDirect.Exit) ($($legacyDirect.Text)); native=$($nativeDirect.Exit) ($($nativeDirect.Text))"
    $missingEvent = Run-Case $Native @('run','events.vibe','--trigger','missing')
    Result 'unknown event reports an error after startup' ($missingEvent.Exit -eq 1 -and $missingEvent.Text -like '*start 3*no event handler matches missing*') "$($missingEvent.Exit) ($($missingEvent.Text))"
    $noPhrase = Run-Case $Native @('run','events.vibe','--trigger')
    Result 'trigger requires a phrase' ($noPhrase.Exit -gt 0 -and $noPhrase.Text -like '*requires an event phrase*') "$($noPhrase.Exit) ($($noPhrase.Text))"
    $vmOnly = Run-Case $Native @('run','events.vibe','--vm','--trigger','missing')
    Result 'explicit VM mode does not dispatch events' ($vmOnly.Exit -eq 0 -and $vmOnly.Text -ceq 'loaded') "$($vmOnly.Exit) ($($vmOnly.Text))"
    foreach ($ticks in @(0,59,60,120)) {
        $left = Run-Case $Reference @('run','timers.vibe','--ticks',[string]$ticks)
        $right = Run-Case $Native @('run','timers.vibe','--ticks',[string]$ticks)
        Result "virtual timers match Rust at frame $ticks" ($left.Exit -eq 0 -and $right.Exit -eq 0 -and $left.Text -ceq $right.Text) "Rust=$($left.Exit) ($($left.Text)); native=$($right.Exit) ($($right.Text))"
    }
    $left = Run-Case $Reference @('run','frame_order.vibe','--ticks=3')
    $right = Run-Case $Native @('run','frame_order.vibe','--ticks=3')
    $expectedFrames = @('frame','frame','once','repeat','frame','repeat') -join "`n"
    Result 'frame updates precede fractional timers' ($left.Exit -eq 0 -and $right.Exit -eq 0 -and ($left.Text -replace '
',"`n") -ceq $expectedFrames -and ($right.Text -replace '
',"`n") -ceq $expectedFrames) "Rust=$($left.Exit) ($($left.Text)); native=$($right.Exit) ($($right.Text))"
    $badTick = Run-Case $Native @('run','timers.vibe','--ticks=-1')
    Result 'negative frame count is rejected' ($badTick.Exit -gt 0 -and $badTick.Text -like '*whole number*') "$($badTick.Exit) ($($badTick.Text))"
    $badTimer = Run-Case $Native @('run','bad_timer.vibe','--ticks=2')
    Result 'zero repeating interval is rejected' ($badTimer.Exit -gt 0 -and $badTimer.Text -like '*greater than 0*') "$($badTimer.Exit) ($($badTimer.Text))"
    $decimalRef = Run-Case $Reference @('run','decimal_math.vibe')
    $decimalNative = Run-Case $Native @('run','decimal_math.vibe')
    $decimalExpected = @('0.5','-1.25','3.25','2.25','5','0','0.5','true','true','1.25') -join "`n"
    Result 'decimal math matches Rust and preserves integer division' ($decimalRef.Exit -eq 0 -and $decimalNative.Exit -eq 0 -and ($decimalRef.Text -replace '
',"`n") -ceq $decimalExpected -and ($decimalNative.Text -replace '
',"`n") -ceq $decimalExpected) "Rust=$($decimalRef.Exit) ($($decimalRef.Text)); native=$($decimalNative.Exit) ($($decimalNative.Text))"
    $decimalApp = Join-Path $stage 'decimal-app.exe'
    $decimalBuild = Run-Case $Native @('build','decimal_math.vibe','--out',$decimalApp)
    $decimalLaunch = $null
    if ($decimalBuild.Exit -eq 0 -and (Test-Path -LiteralPath $decimalApp -PathType Leaf)) {
        $decimalLaunch = Run-Case $decimalApp @()
    }
    Result 'standalone decimal math includes the correct runtime' ($null -ne $decimalLaunch -and $decimalLaunch.Exit -eq 0 -and ($decimalLaunch.Text -replace '
',"`n") -ceq $decimalExpected) "build=$($decimalBuild.Exit) ($($decimalBuild.Text)); app=$($decimalLaunch.Text)"
    $deltaRef = Run-Case $Reference @('run','decimal_delta.vibe','--ticks=1')
    $deltaNative = Run-Case $Native @('run','decimal_delta.vibe','--ticks=1')
    Result 'a tick passes a usable fractional frame delta' ($deltaRef.Exit -eq 0 -and $deltaNative.Exit -eq 0 -and $deltaRef.Text -ceq $deltaNative.Text -and $deltaNative.Text -like '0.016666666666666666*1') "Rust=$($deltaRef.Exit) ($($deltaRef.Text)); native=$($deltaNative.Exit) ($($deltaNative.Text))"
    $chainRef = Run-Case $Reference @('run','branch_chain.vibe')
    $chain = Run-Case $Native @('run','branch_chain.vibe')
    $chainExpected = @('one','two','three','default','done') -join "`n"
    Result 'all conditional branches match Rust' ($chainRef.Exit -eq 0 -and $chain.Exit -eq 0 -and ($chainRef.Text -replace '
',"`n") -ceq $chainExpected -and ($chain.Text -replace '
',"`n") -ceq $chainExpected) "Rust=$($chainRef.Text); native=$($chain.Text)"
    $branchExe = Join-Path $stage 'branch chain.exe'
    $chainBuild = Run-Case $Native @('build','branch_signature.vibe','--out',$branchExe)
    $chainLaunch = $null
    if ($chainBuild.Exit -eq 0 -and (Test-Path -LiteralPath $branchExe -PathType Leaf)) {
        $chainLaunch = Run-Case $branchExe @()
    }
    Result 'standalone conditional chain runs one branch at a time' ($null -ne $chainLaunch -and $chainLaunch.Exit -eq 0 -and $chainLaunch.Text -ceq '1234') "build=$($chainBuild.Exit): $($chainBuild.Text); app=$($chainLaunch.Text)"
    $lineExe = Join-Path $stage 'say lines.exe'
    $lineBuild = Run-Case $Native @('build','branch_chain.vibe','--out',$lineExe)
    $lineLaunch = $null
    if ($lineBuild.Exit -eq 0 -and (Test-Path -LiteralPath $lineExe -PathType Leaf)) {
        $lineLaunch = Run-Case $lineExe @()
    }
    Result 'standalone say prints consecutive lines separately' ($null -ne $lineLaunch -and $lineLaunch.Exit -eq 0 -and ($lineLaunch.Text -replace '\r\n',"`n") -ceq $chainExpected) "build=$($lineBuild.Exit): $($lineBuild.Text); app=$($lineLaunch.Text)"
    $game = Join-Path $repo 'examples/game_demo.vibe'
    $gameRef = Run-Case $Reference @('run',$game,'--ticks=60')
    $gameNative = Run-Case $Native @('run',$game,'--ticks=60')
    Result 'shipped game demo at 60 frames matches Rust output' ($gameRef.Exit -eq 0 -and $gameNative.Exit -eq 0 -and $gameRef.Text -ceq $gameNative.Text -and $gameNative.Text -like '*Current health is 75*') "Rust=$($gameRef.Exit): $($gameRef.Text); native=$($gameNative.Exit): $($gameNative.Text)"
    $badContainsRef = Run-Case $Reference @('run','invalid_contains.vibe')
    $badContainsNative = Run-Case $Native @('run','invalid_contains.vibe')
    Result 'invalid contains exits normally with an error' ($badContainsRef.Exit -gt 0 -and $badContainsNative.Exit -gt 0 -and $badContainsNative.Text -like '*contains requires*') "Rust=$($badContainsRef.Exit); native=$($badContainsNative.Exit) ($($badContainsNative.Text))"
    $badClearRef = Run-Case $Reference @('run','invalid_clear.vibe')
    $badClearNative = Run-Case $Native @('run','invalid_clear.vibe')
    Result 'clear rejects a non-collection without crashing' ($badClearRef.Exit -gt 0 -and $badClearNative.Exit -gt 0 -and $badClearNative.Text -like '*clear requires*') "Rust=$($badClearRef.Exit); native=$($badClearNative.Exit) ($($badClearNative.Text))"
    $badReverseRef = Run-Case $Reference @('run','invalid_reverse.vibe')
    $badReverseNative = Run-Case $Native @('run','invalid_reverse.vibe')
    Result 'reverse rejects a non-list without crashing' ($badReverseRef.Exit -gt 0 -and $badReverseNative.Exit -gt 0 -and $badReverseNative.Text -like '*reverse requires a list*') "Rust=$($badReverseRef.Exit); native=$($badReverseNative.Exit) ($($badReverseNative.Text))"
    $badSortRef = Run-Case $Reference @('run','invalid_sort.vibe')
    $badSortNative = Run-Case $Native @('run','invalid_sort.vibe')
    Result 'sort rejects mixed types without crashing' ($badSortRef.Exit -gt 0 -and $badSortNative.Exit -gt 0 -and $badSortNative.Text -like '*sort requires all numbers or all strings*') "Rust=$($badSortRef.Exit); native=$($badSortNative.Exit) ($($badSortNative.Text))"
    $badCallback = Run-Case $Native @('run','callback_wrong_arity.vibe')
    Result 'callback call reports wrong arity with source line' ($badCallback.Exit -gt 0 -and $badCallback.Text -like '*42*' -and $badCallback.Text -like '*callback_wrong_arity.vibe:5: runtime error: wrong number of arguments for twice*') "$($badCallback.Exit) ($($badCallback.Text))"
    $notCallback = Run-Case $Native @('run','noncallable_map.vibe')
    Result 'ordinary maps are not callable' ($notCallback.Exit -gt 0 -and $notCallback.Text -like '*runtime error*' -and $notCallback.Text -notmatch '(?m)^42$') "$($notCallback.Exit) ($($notCallback.Text))"
    $badKeyRef = Run-Case $Reference @('run','invalid_remove_map_key.vibe')
    $badKeyNative = Run-Case $Native @('run','invalid_remove_map_key.vibe')
    Result 'remove key rejects a non-string key without crashing' ($badKeyRef.Exit -gt 0 -and $badKeyNative.Exit -gt 0 -and $badKeyNative.Text -like '*remove key requires a string key*') "Rust=$($badKeyRef.Exit); native=$($badKeyNative.Exit) ($($badKeyNative.Text))"
    $badIndexRef = Run-Case $Reference @('run','remove_index_range.vibe')
    $badIndexNative = Run-Case $Native @('run','remove_index_range.vibe')
    Result 'remove item rejects an out-of-range index' ($badIndexRef.Exit -gt 0 -and $badIndexNative.Exit -gt 0 -and $badIndexNative.Text -like '*out of range*') "Rust=$($badIndexRef.Exit); native=$($badIndexNative.Exit) ($($badIndexNative.Text))"
    $badPrefixRef = Run-Case $Reference @('run','invalid_prefix.vibe')
    $badPrefixNative = Run-Case $Native @('run','invalid_prefix.vibe')
    Result 'starts with rejects a numeric prefix without crashing' ($badPrefixRef.Exit -gt 0 -and $badPrefixNative.Exit -gt 0 -and $badPrefixNative.Text -like '*starts with requires two strings*') "Rust=$($badPrefixRef.Exit); native=$($badPrefixNative.Exit) ($($badPrefixNative.Text))"
    $left = Run-Case $Reference @('run','try_return.vibe')
    $right = Run-Case $Native @('run','try_return.vibe')
    Result 'return removes its local error handler' ($left.Exit -gt 0 -and $right.Exit -gt 0 -and $right.Text -like '*42*' -and $right.Text -like '*uncaught*' -and $right.Text -notlike '*unexpected*') "Rust=$($left.Exit); native=$($right.Exit) ($($right.Text))"
    $unwindRef = Run-Case $Reference @('run','try_unwind.vibe')
    $unwindNative = Run-Case $Native @('run','try_unwind.vibe')
    Result 'catch restores caller state and break removes the handler' ($unwindRef.Exit -gt 0 -and $unwindNative.Exit -gt 0 -and $unwindRef.Text -like '*failure 9 5*' -and $unwindNative.Text -like '*failure 9 5*' -and $unwindNative.Text -like '*runtime error: outside*' -and $unwindNative.Text -notlike '*unexpected*') "Rust=$($unwindRef.Exit) ($($unwindRef.Text)); native=$($unwindNative.Exit) ($($unwindNative.Text))"
    $noCatch = Run-Case $Native @('check','try_missing_handler.vibe')
    Result 'check rejects a try without a handler' ($noCatch.Exit -gt 0 -and $noCatch.Text -like '*expected if error as NAME*') "$($noCatch.Exit) ($($noCatch.Text))"
    $launch = Join-Path $stage 'standalone launch'
    New-Item -ItemType Directory -Path $launch | Out-Null
    foreach ($file in @('clear_collections','reverse_lists','native_sort','remove_map_key','try_in_function')) {
        $source = "$file.vibe"
        $ref = Run-Case $Reference @('run',$source)
        $portable = Join-Path $launch "$file.exe"
        $build = Run-Case $Native @('build',$source,'--out',$portable)
        $run = $null
        if ($build.Exit -eq 0 -and (Test-Path -LiteralPath $portable -PathType Leaf)) {
            $originalPath = $env:PATH
            Push-Location $launch
            try {
                $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
                $run = Run-Case $portable @() $launch
            } finally {
                $env:PATH = $originalPath
                Pop-Location
            }
        }
        Result "standalone build and launch $file" ($ref.Exit -eq 0 -and $null -ne $run -and $run.Exit -eq 0 -and $ref.Text -ceq $run.Text) "build=$($build.Exit) ($($build.Text)); expected=$($ref.Text); standalone=$($run.Text)"
    }
    foreach ($badString in @('unterminated_interpolation.vibe','invalid_interpolation.vibe')) {
        $left = Run-Case $Reference @('check',$badString)
        $right = Run-Case $Native @('check',$badString)
        Result "check rejects $badString" ($left.Exit -gt 0 -and $right.Exit -gt 0 -and $right.Text -like '*interpolation*') "Rust=$($left.Exit); native=$($right.Exit) ($($right.Text))"
    }
    $badJoinRef = Run-Case $Reference @('run','invalid_join.vibe')
    $badJoinNative = Run-Case $Native @('run','invalid_join.vibe')
    Result 'join rejects an incorrect separator type' ($badJoinRef.Exit -gt 0 -and $badJoinNative.Exit -gt 0 -and $badJoinNative.Text -like '*join requires a string separator*') "Rust=$($badJoinRef.Exit); native=$($badJoinNative.Exit) ($($badJoinNative.Text))"
    foreach ($file in @('missing.vibe','invalid.vibe')) {
        foreach ($verb in @('check','run')) {
            $a = Run-Case $Reference @($verb,$file)
            $b = Run-Case $Native @($verb,$file)
            Result "$verb rejects $file" ($a.Exit -gt 0 -and $b.Exit -gt 0) "Rust=$($a.Exit) ($($a.Text)); native=$($b.Exit) ($($b.Text))"
        }
        $refOut = "rejected-rust-$file.exe"
        $nativeOut = "rejected-native-$file.exe"
        $a = Run-Case $Reference @('build',$file,'--out',$refOut)
        $b = Run-Case $Native @('build',$file,'--out',$nativeOut)
        $nativeClean = -not (Test-Path -LiteralPath $nativeOut)
        if ($file -eq 'invalid.vibe') {
            # The legacy build may accept this syntax even though its check and run reject it.
            # Keep the stricter native result as the release gate and report the reference behavior.
            $refArtifact = Test-Path -LiteralPath $refOut -PathType Leaf
            Write-Output "INFO legacy build of invalid.vibe: exit=$($a.Exit); executable=$refArtifact"
            Result "native build rejects $file without an executable" ($b.Exit -gt 0 -and $nativeClean) "native=$($b.Exit) ($($b.Text)); no artifact=$nativeClean"
        } else {
            $clean = -not (Test-Path -LiteralPath $refOut) -and $nativeClean
            Result "both builds reject $file without an executable" ($a.Exit -gt 0 -and $b.Exit -gt 0 -and $clean) "Rust=$($a.Exit) ($($a.Text)); native=$($b.Exit) ($($b.Text)); no artifacts=$clean"
        }

    }
    foreach ($i in @(@('rust',$Reference),@('native',$Native))) {
        $output = $i[0] + '-hello.exe'
        $built = Run-Case $i[1] @('build','hello.vibe','--out',$output)
        $ok = $built.Exit -eq 0 -and (Test-Path -LiteralPath $output -PathType Leaf)
        Result "$($i[0]) build honors --out" $ok "$($built.Exit) ($($built.Text))"
        if ($ok) {
            $ran = Run-Case (Join-Path $stage $output) @()
            Result "$($i[0]) standalone output" ($ran.Exit -eq 0 -and $ran.Text -ceq 'hello') "$($ran.Exit) ($($ran.Text))"
        }
    }
} finally { Pop-Location }
Write-Output "Compatibility: $script:passed passed; $script:failed failed; fixtures and outputs: $stage"
if ($script:failed) { exit 1 }
