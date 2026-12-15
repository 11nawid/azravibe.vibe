# Windows compatibility gate

Run from the repository with PowerShell 7:

    pwsh -NoProfile -File tools/test_windows_compat.ps1

The default reference is target/release/azra.exe; the default native build is
target/azra_next_windows.exe. Use -Reference and -Native to select other builds.
Ordinary checks compare successful exit status, not instructional or error
wording. Successful runs must print the expected text, file I/O must write a
fresh payload for each implementation, and rejected inputs must return a
nonzero error exit instead of crashing or hanging. A standalone hello program
must build to the specified output path and work when launched directly.

Fixtures and outputs stay in a new target/windows-compat-* directory for each
run. The suite returns exit code 1 if any check fails. Each child has a
15-second deadline; a timeout is a failure, including for rejected input.

## Initial baseline

The Windows reference and native binaries agree on successful runs for hello,
loops, signed remainder, relative imports, and file I/O. Both reject missing
files and produce a working standalone hello executable using the supplied
output path.

The original native binary passed 18 of 20 checks. Its check and run
commands accepted the incomplete statement "set x to", which the reference
rejects. The assignment-diagnostic fix now makes the native check, run, and
build commands reject that statement. The rebuilt candidate passed the initial 20 checks. The expanded 24-check
gate includes valid list/map assignments and negative builds. Its invalid
build check deliberately requires the stricter native behavior: the legacy
Rust build returns success and writes an executable for the malformed
assignment, whereas the native build rejects it without creating a file.

To check the rebuilt candidate:

    pwsh -NoProfile -File tools/test_windows_compat.ps1 -Native target/azra_compat_candidate.exe

The candidate is a separate binary; it does not replace the installed compiler.

## Before making native Windows the default

The candidate now reports its native version and the separate preview installer
works without setup-path or setup-vscode. The public installer still depends on
those commands. Do not switch its default until clean-machine installation,
optional editor setup, and updates are tested.

Expand coverage to multi-module apps, command-line diagnostics, and more
standard-library workflows. Test a clean Windows install without Rust,
including version reporting, PATH setup, and optional VS Code setup. Keep the
Rust build as a labeled fallback until those checks pass. The release gate is a starter, not general feature equivalence.

## Expanded language coverage

The required suite checks functions and local values, list removal, scalar and
nested JSON, exact UTF-8 output and Unicode character counts. Flat arrays,
objects and nested JSON no longer fail in the native candidate; Unicode length
now counts code points instead of bytes. The gate covers 40 checks, not general
feature equivalence. See docs/native_json.md for the remaining JSON differences.
