# Native source diagnostics

The native Windows CLI reports common syntax and import errors as
`file:line: error: message`, followed by the original source line. For example:

```text
src/settings.vibe:4: error: expected a value after to in assignment
    set port to
```

The line refers to the actual file, not to the combined source after imports
are expanded. Diagnostics apply to `azra check FILE`, `azra run FILE`,
`azra build FILE`, and the file runner used by `azra test`.

This pass covers incomplete assignments and output statements, unterminated
strings, malformed or missing module imports, and missing block punctuation
or bodies. It reports the first source error it finds. See [runtime error locations](native_runtime_locations.md) for interpreted runtime errors. Errors reported by the registry have their own diagnostics. The preview
does not yet show exact token columns or source locations for every compiler
or runtime error.
