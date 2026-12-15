# Native project tests

Run a single source file with the native Windows compiler:

    azra test path/to/tests.vibe

Example:

    set input_value to 21

    define double with n:
        give back n * 2

    test "doubles a number":
        set actual to double with input_value
        assert equals actual, 42

    test "can reuse setup":
        assert equals input_value, 21

To run a whole test folder, use:

    azra test tests

Folder mode recursively finds .vibe files containing top-level test headers,
then runs them in deterministic path order. It skips junctions and
symlinks encountered during discovery. Files without test headers are skipped without running their setup.
Each selected file runs in a separate native CLI process, so assertion, compile,
or import failures in one file do not prevent the remaining files from running.
The summary counts passing and failing files, and returns a nonzero exit code
if a file fails or a folder cannot be scanned.

In single-file mode, the file and its recognized imports are expanded once. The runner compiles the
file with its top-level tests represented as generated functions, runs normal
top-level setup exactly once, and calls tests in source order. Each test prints
a RUN line before execution and a PASS line only if it returns normally. A file
with no tests reports that and does not execute its setup. Running azra test
without a path searches the tests directory. To run the compiler's fixture
suite from the source checkout, use azra test --bootstrap.

## Native preview limits

- Use top-level test headers with quoted names and a trailing colon, with no
  inline comment after the colon. The first body statement must have the
  native compiler's four-space indentation. Nested test definitions and
  explicit give back statements inside tests are rejected.
- Within one file, the runner stops at the first runtime error or failed
  assertion. The RUN line names the active test. Directory mode continues
  with other files, but does not run later tests in the failing file.
- The native VM gives each generated function its own local bindings.
  Setting an existing scalar from within a test shadows it locally; the Rust
  runner can update a binding in the enclosing scope. Mutable lists, maps,
  filesystem effects, and other shared resources are not reset between tests.
  Tests should not rely on another test changing their setup.
- The full native language and standard-library coverage applies; the runner
  does not make Rust-only features work. Names beginning with
  azra_project_test_generated_ are reserved during test compilation.

## Smoke test

    pwsh -NoProfile -File tools/test_native_project_tests.ps1 -Compiler target/azra_project_test_candidate.exe

For a compiler built before CLI integration, add -ModuleOnly to exercise the
same runner through an isolated Azravibe driver. This mode does not verify
the azra test dispatch.

To verify folder discovery and failure isolation on Windows:

    pwsh -NoProfile -File tools/test_native_project_test_folders.ps1 -Compiler target/azra_directory_tests_candidate.exe
