# Self-hosted Azravibe compiler


## Windows native rebuild

The current Windows rebuild is documented in [Native bootstrap verification](../docs/native_bootstrap_verification.md).
A compatible native compiler can run its own bootstrap command without a Rust
compiler or a Rust-built Azravibe interpreter. The verification script stages two
native generations and compares their hashes before running smoke tests.

The round notes below document earlier checkpoints and known language feature
gaps. They are not the current Windows rebuild instructions.

This directory is the beginning of a compiler and runtime written **in Azravibe
itself** (`.vibe`), not in Rust, C, C++ or JavaScript.

## Why this exists

The original `src/` implementation is a Rust interpreter with a C++ native
layer. That was a bootstrap implementation, not the final language. The goal is
that the compiler, VM, standard tooling and apps are Azravibe programs, with a
one-time bootstrap used only to run the first compiler.

## Files (all under 500 lines)

| File | Lines | Purpose |
| --- | --- | --- |
| `core.vibe` | 230 | lexer helpers, tokens, AST builders |
| `parser.vibe` | 182 | expression parser and precedence |
| `emit.vibe` | 117 | bytecode instruction emitters |
| `compile_block.vibe` | 302 | statement compiler, loops, patches |
| `compiler.vibe` | 91 | program entry point, functions, prologue |
| `vm.vibe` | 347 | Azravibe stack VM |
| `pe.vibe` | 212 | byte primitives, PE headers, imports |
| `codegen.vibe` | 373 | bytecode to x64 machine code |
| `protect.vibe` | 17 | HMAC integrity and obfuscation |
| `run.vibe` | 9 | compiles and runs the demo |
| `tests/*.vibe` | 1–16 | self-host, feature and native tests |

The compiler is split into small modules for maintainability. The self-host
test concatenates them into a generated source, so no maintained file exceeds
500 lines.

## Supported subset (Round 1)

The self-hosted compiler currently supports:

- `set NAME to EXPR` and comma-separated list literals
- `set key "k" of MAP to VALUE`
- `say VALUE, VALUE, ...` (space-joined, like the real language)
- `add` / `subtract` / `multiply` / `divide`
- numbers, strings, booleans, lists, maps, variables
- `+ - * / modulo`, all comparisons, `and`, `or`, `not`
- `if` / `otherwise`, `while`, `repeat`, nested loops
- `define NAME with a, b:` and user function calls (`NAME with a, b`)
- builtins: `length`, `uppercase`, `lowercase`, `trim`, `round`, `floor`,
  `ceil`, `abs`, `sqrt`, `sin`, `cos`, `tan`, `exp`, `log`, `log10`, `min`,
  `max`, `magnitude`, `normalize`, `to json`, `parse json`, `read file`,
  `file exists`, `item`, `key`, `join`, `split`, `current time`,
  `random decimal`, `empty list`, `empty map`

Also supported: `for each ... in ...`, `repeat with i from a to b [by n]`,
`skip next`, `stop loop`, bare function-call statements, escape sequences in
string literals and the `replace` builtin.

Not yet supported: `use` modules, events, timers, `try`, host functions and
native GUI calls.

## Honest status

**Round 1 is complete.** The compiler compiles its own source into bytecode,
and running that bytecode on the Azravibe VM produces **byte-identical** output.
Verified by `bootstrap/tests/selfhost.vibe`
(`self-host fixed point passed: 3775 instructions`). All regression tests pass.

Key fixes that closed the gap: `contains`/`starts with` operators, zero-arg
function calls in the VM, `remove item` statements, correct `strip_colon` for
quoted strings containing colons, shared global state across VM calls, and
proper break/continue patching.

## Round 2 progress

`codegen.vibe` now emits a complete **1536-byte PE32+ console executable**
entirely in Azravibe: DOS/PE/COFF headers, optional header, import directory for
`kernel32.dll` (`GetStdHandle`, `WriteFile`, `ExitProcess`), `.text` and
`.idata` sections, and x64 machine code that prints a message and exits 0.
Verified by `bootstrap/tests/native.vibe` and by running the generated EXE:

```
AZRA NATIVE HELLO
exit:0
```

`bootstrap/tests/bytecode_native.vibe` closes the loop: `.vibe` source is
compiled to bytecode by the self-hosted compiler, then translated to x64
machine code and emitted as a PE. The generated EXE prints
`AZRA NATIVE BYTECODE` and exits 0.

`codegen.vibe` now translates `jf`/`jmp` to native branches via a two-pass
address map and implements comparisons, so conditionals compile to working
native code (`bootstrap/tests/jumps.vibe`, `native jump test passed: 3 branches`).

Variables get distinct writable slots in `.idata`, and `native_print.vibe`
implements x64 integer-to-decimal conversion, so `set x to 12 / add 5 to x /
say x` compiles to an EXE that prints `17` (`variables_native.vibe`).

`protect.vibe` adds HMAC-SHA256 integrity + base64url obfuscation to bytecode
bundles. See `SECURITY.md` for the honest limits.

The native GUI round is implemented and verified locally. `loader.vibe`
resolves `use` modules, `pe_imports.vibe` / `native_win64.vibe` provide a
multi-DLL Win32 import table and host-call ABI, and `std/nativegui.vibe`,
`std/nativegui_draw.vibe` and `std/nativegui_layout.vibe` give users a native
GUI app framework written only in `.vibe`.

Verified locally:

- `bootstrap/tests/gui_native.vibe` — GUI PE generation passes.
- `bootstrap/tests/gui_framework_native.vibe` — framework example EXEs build.
- Compiled `bootstrap/tests/gui_auto_probe.vibe` runs as a real Win32 window,
  prints `GUI_WINDOW_OK` and `GUI_EXIT`, and exits 0.
- `examples/native_counter.vibe` builds a 9216-byte EXE whose real window title
  is `Azra Native Counter`.
- `examples/native_canvas.vibe` builds a 10752-byte EXE whose real window title
  is `Azra Native Canvas`.

Studio and Player are separate projects and are not part of this repository.
No project file or wrapper EXE is required for GUI apps.

## Run it

From the repository root:

```sh
azra run bootstrap/run.vibe
azra run bootstrap/tests/self_test.vibe
```

`azra.exe` here is only the bootstrap host that runs the first Azravibe compiler.

## Roadmap status

1. **Compiler** — complete enough to compile its own source and to compile the
   native test apps. Some features remain for the general VM.
2. **Self-hosting** — complete; the fixed point passes.
3. **Native code emitter** — working for the supported bytecode subset,
   including console output, variables, arithmetic, branches, string handling
   and Win32 host calls.
4. **Native UI for user apps** — working framework with real Win32 windows,
   widgets, drawing, menus, dialogs and event loops, written in `.vibe`.
5. **Tooling** — formatter, LSP and package manager are still in `src/` and
   have not been rewritten in Azravibe.

`azra-app/` was a temporary test app and is intentionally not used. GUI test
apps are single `.vibe` source files under `bootstrap/tests/` and `examples/`.

## Round 1 (remove Rust from the build pipeline) — work in progress

**Not complete.** Do not use the commands below as evidence of a Rust-free
toolchain yet.

Verified in this working tree:

- All 15 standalone `bootstrap/tests/*.vibe` programs pass with the Rust host.
- The 3-string concat EXE and the GUI auto EXE were generated from Azravibe source
  with `build_bytecode_exe` and run on Windows: stdout was
  `AZRA  NATIVE  CONCAT` and `GUI_WINDOW_OKGUI_EXIT`, both with exit 0.
- `tools/azra_cli.vibe` is an Azravibe-written CLI source exposing `build`, `run`,
  `check` and `test`. `tools/bootstrap_cli.vibe` compiles it once with the Rust
  host and emits a native PE32+ `azra.exe`.
- A second approach is now drafted: a numeric bytecode VM written entirely in
  `.vibe` (`tools/azra_vm.vibe`, `vm_core.vibe`, `vm_builtins.vibe`,
  `vm_json.vibe`, `vm_host.vibe`) plus Win32/msvcrt host helpers. The build
  driver compiles it to 16,709 bytecode instructions, embeds the CLI bytecode
  as numeric data, emits x64 code and writes a ~914 KB PE32+ image.
- Two codegen bugs were fixed: the fixed-idata console path passed 64-bit VAs
  where RIP-relative RVAs were required (generated console EXEs crashed), and
  that path ignored `funcdef` parameters when allocating variable slots. Large
  programs are now routed through the relocatable multi-DLL PE builder.

Still unfinished (these are the reasons the round is **not** complete):

- The direct bytecode-to-x64 `azra.exe` is a valid PE but crashes with a stack
  overflow: direct translation does not implement lists, maps, string
  variables, `div`/`mod`, JSON builtins, raw binary file writes or argv.
- The VM-backed `azra.exe` now loads on Windows (the earlier
  `ERROR_BAD_EXE_FORMAT` was caused by a gap between the `.text` and `.idata`
  RVAs; the builder now computes `.idata` from the measured text size). It
  executes the VM prologue and opcode loop, then faults. A later pass added an
  argv loop in `tools/azra_cli.vibe` plus extra relocatable host stubs
  (`host_poke_byte`, `host_base`) in `tools/bootstrap_cli.vibe`; its syntax
  errors (parentheses, unsupported by the language) were fixed and the driver
  builds again. The fault persists: even a direct `ExitProcess with 0` from VM
  bytecode crashes. Two real bugs were found and fixed: (1) `native_emit.vibe`
  did not pop its compile-time type stack for `store`, `addto`, comparisons,
  `sub`, `mul`, `jf` or `ret`; and (2) IAT/user calls push a result onto the
  native stack that statement-form calls never consume, leaking 8 bytes per
  call. All VM statement calls now assign their result to `ignored_result`,
  and a debugger confirms `RSP` is stable across 120+ calls. The crash moved
  to address `0x440000` during the first heap allocation (`host_new` /
  `host_poke`) for a pushed numeric value. The EXE cannot yet replace the Rust
  host for `check`, `build`, `run` or `test`.
- No verification has been completed with every Rust `azra.exe` unavailable.
  Hiding only the installed binary is not enough: `target/debug/azra.exe` and
  `target/release/azra.exe` are also Rust hosts and were still reachable.
- The Rust bootstrap requirements described above remain accurate until the
  native CLI actually works.

## Round 1 debugging pass (latest session)

A systematic pass with a Win32 debugger and instrumented VM sources found and
fixed several genuine compiler/VM bugs (all in `.vibe`, no Rust touched):

- **Return convention.** `compiler.vibe` now emits a `push 0` before the
  implicit `ret` of every function. The native epilogue always pops one value
  into RAX, so void functions no longer eat their return address. This was the
  cause of the random `0x4x0000`/`0x5x0000` access violations. Verified with a
  minimal native EXE (`target/ret_test.vibe`) that calls both value-returning
  and void functions: it prints `val 2 ... val 6` and exits 0.
- **Operand order.** `compile_block.vibe` now emits the target before the value
  for `subtract` and `divide`, so `subtract 3 from x` computes `x - 3` instead
  of `3 - x`. Verified with `target/sub_test.vibe`: prints `x 7`.
- **`setkey` pop order.** `tools/azra_vm.vibe` now pops key, map, value in the
  order the compiler emits them, so `set key ... of map to ...` no longer
  treats a numeric payload as a pointer.
- **Builtin name pools.** CLI bytecode interns call names in the `.idata`
  string pool while `vm_init_names` bound them to `.text` literals, so every
  builtin call fell through to `vm_null`. `vm_fix_names` (generated by
  `tools/bootstrap_cli.vibe`, called from `vm_boot`) rebinds them to the CLI
  pool.
- **Map/list backing store.** `vm_empty_map`/`vm_empty_list` now allocate
  enough heap for entries; previously entries at `+16`/`+8` overwrote object
  headers.
- **`lte`/`gte`** opcodes in `vm_bcmp` were swapped and are now correct.

Two further issues were found in a second pass:

- **Function parameters shared one global slot.** `collect_vars` in
  `bootstrap/codegen.vibe` now prefixes variables with their owning function,
  and `native_emit.vibe` resolves `name` to `func.name` when present. A minimal
  native EXE (`target/param_test.vibe`) that calls `inner with 99` from
  `outer with 5` now prints `5` instead of `99` (the interpreter already
  printed `5`).
- **The generated PE failed to load with `ERROR_BAD_EXE_FORMAT`.** Windows
  requires section RVAs to be contiguous: `.text` must fill the gap up to
  `.idata`. Both `tools/bootstrap_cli.vibe` and `bootstrap/codegen.vibe` now
  emit `idata_rva - 4096` as the `.text` VirtualSize, and the CLI builder leaves
  two pages of slack so the second emission pass cannot grow `.text` into
  `.idata`. The native CLI PE now **loads** on Windows; it still faults later
  in the VM. The CLI argv builtin was renamed to the single identifier
  `get_argv` so the self-hosted parser emits an actual `call` for it.
- **`vm_payload` now guards a null pointer** and returns 0 instead of calling
  `host_peek(8)`. With this guard the native CLI PE **loads and runs**: it
  prints its usage text and exits 0. Command dispatch (`check`/`build`/`run`/
  `test`) is not yet correct - the VM still falls through to the help path -
  so this is not yet a usable Rust replacement.

A parser ambiguity was also fixed in `tools/azra_vm.vibe`: the `jf` opcode
used `if vm_payload with v equals 0:`, which the self-hosted parser compiled
as `vm_payload with (v equals 0)`. It now assigns `set pv to vm_payload with
v` first and compares `pv`, which is the intended condition.

Verification after the fixes: `bootstrap/tests/selfhost.vibe` passes with a
new fixed point of **3848 instructions**, and every native-codegen test
(`native`, `bytecode_native`, `variables_native`, `jumps`, `concat_native`,
`gui_native`, `gui_framework_native`) still passes.

**Honest status: Round 1 is still not complete.** The VM-backed native CLI
still faults at runtime (now around the `main`/`cli_args` dispatch, roughly
CLI bytecode pc 450). Remaining known issues include: `length of argv`
returning 32 for an empty list inside `main`, `or`/`and` bytecode ops not
being implemented by the VM, and native codegen missing `div`/`mod`
operations. The Rust-free acceptance test has not been run. All earlier
caveats in the previous section still apply.

## Azravibe-written formatter

tools/fmt.vibe formats .vibe sources: tabs become four spaces, each block is
indented with exactly four spaces per level, comment-only lines keep their
indentation and trailing whitespace is removed. Verified by
`bootstrap/tests/fmt.vibe` (`formatter test passed`).

### Standalone apps in the Windows native preview

`azra build app.vibe --out app.exe` uses direct machine code where supported.
For programs that use maps, collection mutations such as sorting, or error
handling, it can include the Azravibe runtime in the same executable. Use
`--runtime` to select that path explicitly. It resolves source imports at build
time and includes the expanded source (up to 8 MiB); it does not hide the source
or bundle data files opened by the program at runtime. The generated app needs
neither Rust nor a separate Azravibe installation.

The preview's `azra run program.vibe` also runs top-level `when game starts:`
handlers. Pass `--trigger "event phrase"` multiple times to run named handlers
in order. Pass `--ticks N` to advance a virtual 60 Hz clock without waiting
in real time. The runner fires `when game updates:` handlers
before the timers due on each frame. Top-level `after N seconds:` and
`every N seconds:` accept literal durations with up to three decimal places.
This preview caps frame counts at 1,000,000 and does not yet provide
timers in standalone apps. Frame update handlers may receive the numeric delta.

The native runner supports finite decimal literals, mixed integer and
decimal arithmetic and comparisons, and JSON fractional/exponent values.
Integer division stays unchanged. Decimal remainder and decimal sorting
are not yet supported by the Windows preview.

The Windows native preview also supports `read line` in scripts and in
standalone apps. It reads the next line from standard input, returns an
empty string for a blank line, and returns `null` at end of input.

### Experimental native editor server

The Windows self-hosted compiler exposes `azra lsp` over stdio for testing.
It formats unsaved buffers and reports the first syntax issue as you type.
For local file imports inside the workspace it links a nested syntax error
to its source line and prefers unsaved buffers over disk. Scans are bounded;
network paths, junctions, and external package resolution are not supported.
Completions, hover, and jump to definition are not yet available.
The bundled VS Code extension still uses its
existing compiler-based diagnostics.

Run the protocol smoke test with Node.js:
```powershell
node tools/test_native_lsp.cjs target/azra.exe
```
