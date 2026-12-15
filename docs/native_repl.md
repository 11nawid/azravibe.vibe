# Native interactive prompt on Windows

Run `azra repl` with the native Windows preview. Use `say` to display a value:

```text
azra> set x to 40
azra> say x + 2
42
azra> define double with number:
...     give back number * 2
...
azra> say double with 21
42
```

A blank line runs an indented block. The session retains variables and
functions without rerunning earlier statements. Use `:vars` to see your
variables, `:reset` to start over, `:cancel` to drop an unfinished block, and
`:help` to list commands. Exit with `:quit`, `leave azra`, or end-of-input.

The preview handles scripted input as well as a terminal. Common errors
such as a missing assignment value, wrong function arity, and division by
zero are reported without ending the session. Changes made before a runtime
error are not undone. Other host failures, such as a file write failing, can
end the session. Imports, shell commands, saved history, completion, and
the Rust REPL's editor features are not part of this preview. Use
`azra run FILE` to run code with imports.
