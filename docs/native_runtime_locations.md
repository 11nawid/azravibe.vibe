# Native runtime error locations

For source executed with `azra run FILE` or `azra test FILE|FOLDER`, the
native interpreter reports supported runtime errors with the original
file, line, and source text. This includes assertions, division and
modulo by zero, explicit errors, unknown callable names, and incorrect
function argument counts.

```text
src/checks.vibe:12: runtime error: assertion failed: equals 2 3
        assert equals 2, 3
```

Imported functions report their own file and line. After a successful
function call the interpreter restores the caller’s source location.
Test bodies retain their original source lines through the transformation
performed by the project test runner.

This is a source-level diagnostic, not a native crash debugger. It does
not add stack traces, source locations to standalone Windows executables,
or diagnostics for all host failures. `azra repl` and `azra eval` do not
have a source-file location to report.
