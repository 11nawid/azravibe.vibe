# JSON in the native Windows VM

The native VM supports JSON arrays and objects at any nesting level that fits
its heap, plus strings (including UTF-8 and Unicode escapes), signed 64-bit
integers, booleans and null. Object keys and control characters are escaped
when serializing. For duplicate keys, the last value wins. If a VM list or map
contains a reference to itself, serialization emits null for that reference.

Malformed input and unsupported numbers (fractional or exponent notation)
return null. The native VM currently uses NUL-terminated strings, so escaped
NUL is unsupported. This differs from the Rust parser, which reports a parse
error for malformed input rather than returning null.

Run the native regression tests in PowerShell 7:

    ./tools/test_native_json.ps1 -Native ./target/azra.exe
