# Native toolchain migration

The Windows x64 self-hosting milestone is verified: two successive native
generations matched byte for byte and built a working executable. The legacy
Rust implementation remains the reference and fallback. This list tracks the
separate job of making native Azravibe the default download.

## First preview

- [x] Check, run, build, and bootstrap with a native Windows executable.
- [x] Add a Windows comparison suite and reject incomplete assignments in the
  native check, run, and build commands.
- [x] Report the native version, execute quoted source with eval, and support
  quoted Windows paths in command-line arguments.
- [x] Package and install a local Windows preview with checksum checking. Smoke
  tests cover paths containing spaces and building and running an executable.
- [ ] Test the preview on a clean Windows machine with no Rust installed.
- [ ] Verify release assets, install/update, PATH setup, and optional editor
  setup end to end. The normal installer must stay unchanged until these pass.

## Feature-by-feature replacement

1. Developer commands: the preview includes formatting, recursive project
   tests, project scaffolding, and a stateful REPL. REPL imports and saved
   history still need native coverage.
2. Core language and diagnostics: collections, modules, UTF-8 text, JSON,
   numeric types, exceptions, and event handling. Common source errors now
   identify the original file and line. The interpreter also reports source
   locations for common runtime errors. Token columns and native executable
   diagnostics still need coverage.
3. Standard library and apps: filesystem, clocks, networking, and GUI workflows.
   Verify actual programs, not just whether they compile.
4. Ecosystem: native local links and an offline versioned registry work for
   direct dependencies. Transitive resolution, the language server, VS Code
   setup, and installer updates still need native coverage.
5. Platform parity: Linux and macOS require their own executable formats and
   host integration. Windows success does not establish support on either.

Use docs/windows_compatibility.md for comparisons and
docs/windows_native_install.md for local preview verification. Before changing
the default release, compare startup, compilation, memory use, and executable
performance on multiple workloads with matching output.
