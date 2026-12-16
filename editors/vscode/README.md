# Azravibe VS Code extension

The packaged extension adds syntax highlighting for `.vibe` files and the
**Azravibe: Run Current File** command. Both work with the self-hosted Windows
compiler. If it isn't on PATH, set `azra.executable` to the executable's full
path in VS Code settings. The command uses the saved file on disk.

To install the package, choose **Extensions: Install from VSIX** in VS Code
and select `install/azra-vibe.vsix` from this repository.

Language server features are optional. They currently require both the
`vscode-languageclient` dependency and a compiler that advertises `lsp`.
The standalone VSIX does not include that dependency.
