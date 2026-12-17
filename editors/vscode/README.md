# Azravibe VS Code extension

The packaged extension adds syntax highlighting for `.vibe` files and the
**Azravibe: Run Current File** command. Both work with the self-hosted Windows
compiler. If the compiler isn't on PATH, set `azra.executable` to its full
path in VS Code settings. Run uses the saved file on disk.

In trusted workspaces, the extension checks saved files by default and can
check unsaved edits with compilers that support editor snapshots. Use
`azra.diagnosticsOnSave` and `azra.diagnosticsWhileTyping` to control these checks.

## Try the native editor server on Windows

Install the VSIX with **Extensions: Install from VSIX**. Set
`azra.executable` to a self-hosted Windows build that lists experimental
`azra lsp` with syntax checks in its help. Enable **Azravibe: Native
Language Server** (`azra.nativeLanguageServer`) and reload the window.

This opt-in uses one local server for syntax diagnostics, links to errors in
local imports, and **Format Document**. It works offline without extra npm
dependencies. It is off by default; if the server fails to start or exits,
the extension uses its existing compiler checks instead. Reload after
changing the compiler path or opting in or out.
