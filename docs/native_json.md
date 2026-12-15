# JSON in the native Windows VM

The native VM supports JSON arrays and objects at any nesting level that fits
its heap, plus strings (including UTF-8 and Unicode escapes), signed 64-bit
integers, booleans and null. Object keys and control characters are escaped
when serializing. For duplicate keys, the last value wins. If a VM list or map
contains a reference to itself, serialization emits null for that reference.

In the native interpreter, malformed input and unsupported numbers (fractional
or exponent notation) raise a catchable error. The literal JSON value null
still decodes successfully. Escaped NUL remains unsupported because the VM
uses NUL-terminated strings. The bundled std/json module includes is_json,
which distinguishes a successful null parse from an error.

Run the native regression tests in PowerShell 7:

    ./tools/test_native_json.ps1 -Native ./target/azra.exe
