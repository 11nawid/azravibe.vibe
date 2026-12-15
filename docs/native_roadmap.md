# Native toolchain migration

**Goal:** Run and ship Azravibe from the self-hosted compiler, with no Rust
toolchain needed to install, use, rebuild, or test it. Windows x64 is the first
release target. Keep Rust as a reference and rollback option until the
supported-platform matrix is covered.

## How to close a gap

1. Take the inventory from the Rust CLI help, the AST and built-in enums in
   `src/ast/`, and the existing examples and tests. Record each command flag,
   syntax form, built-in overload, and target with a runnable case. Do not
   count a category as covered just because one example works.
2. Run matching inputs in both CLIs. Check output, exit status, diagnostics,
   file changes and any produced executable. Document intentional differences
   rather than making the native compiler copy known bugs.
3. Implement behavior in `.vibe`, add the smallest regression that fails on
   the old native compiler, then make it part of the native preview gates.
4. Rebuild twice without Rust and run the packaged build on a fresh Windows
   machine. Push tested changes in small commits. Keep this checklist current.

## Work queue

| Area | Working in the Windows preview | Remaining work / acceptance gate |
| --- | --- | --- |
| CLI and developer tools | `--version`, help, `check`, `run`, `build --out`, `eval`, REPL, `fmt`, `test`, `init`, bootstrap | Audit every flag: `build --name`, `run --ticks`, repeatable `--trigger`, and the legacy VM path; decide whether a separate VM flag is still useful. Match no-argument REPL, history, imports, quoting and exit behavior. |
| Core syntax | Basic assignments, comparisons, functions, loops, lists, maps, imports | Test every AST statement and expression; port missing destructuring, aliasing and namespace behavior, nested scopes, object types, interpolation, exception handling, timer and event semantics where missing. |
| Numeric and library behavior | Integer arithmetic, common string/list/map operations, UTF-8, nested integer JSON | Audit each `Builtin` overload. Add decimal math and JSON numbers, numeric edge cases, vec3 and color, collection ordering and mutations, filesystem, clocks and random helpers. Test malformed and boundary inputs. |
| Project packages | Local links and direct version-locked offline dependencies | Complete manifest operations including `pkg remove`; then transitive graphs, per-parent resolution, cycles, version conflicts and reproducible locks. Audit registry and cache behavior against the Rust package manager. |
| Apps and output targets | Native Windows executables and tested GUI fixtures | Exercise `gui-native`, browser GUI and HTTP server commands; validate real apps, native host behavior, timers, and any WASM targets that are actually shipped. Audit file/network permissions against the legacy runner. |
| Diagnostics and performance | Original file and line for common compile and interpreted runtime errors | Add columns and equivalent locations for other execution modes. Compare startup, compile, interpreted run, compiled programs and peak memory. Avoid running a VM inside a VM where a tested direct path can preserve behavior. |
| Editor tools | Existing extension can be used separately | Port and test stdio LSP lifecycle, diagnostics, completion, hover and any other existing Rust capabilities; verify VS Code installation, including offline behavior where supported. |
| Windows distribution | Action artifact installed on a clean Windows runner without Rust | Verify release ZIP/checksum, fresh install, upgrade from Rust release, rollback, PATH and optional editor setup. Run representative projects and verify documented support before switching the default. |
| Linux and macOS | Not established by Windows verification | Inventory legacy targets, add native executable and OS integration for each supported target, and test install, execution, bootstrap and updates independently. |

## Release and Rust retirement

- [x] Two successive native Windows generations match byte for byte.
- [x] Package and install a native preview on a Windows runner without Rust.
- [ ] Publish a clearly labeled Windows native release candidate after the
  clean-install and upgrade checks pass. Leave the current stable release intact.
- [ ] Switch the Windows default when release-critical parity and upgrade /
  rollback checks pass. Note any intentional differences in release notes.
- [ ] Stop shipping the Rust build when all supported targets have a verified
  native alternative. Remove Rust sources and Cargo from the normal build
  only after the compatibility tests no longer rely on them and the legacy
  source remains recoverable from a tag.

See [Windows compatibility](windows_compatibility.md),
[preview installation](windows_native_install.md) and
[native bootstrap verification](native_bootstrap_verification.md).

