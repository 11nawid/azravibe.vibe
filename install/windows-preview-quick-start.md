# Try the self-hosted Azravibe preview on Windows

This preview works on Windows x64 and does not require a Rust installation
or a repository checkout. Extract the download and keep its files together.

Open PowerShell 7 in the extracted folder:

```powershell
.\install-native-preview.ps1 -AddToSessionPath
azra.exe --version
```

This installs into your local Azravibe preview folder. The switch makes
the preview available in this terminal, without changing permanent PATH
or replacing the public release you already have installed.

If your computer blocks PowerShell scripts, do not change its security
settings. You can still compare the ZIP's SHA-256 from
`Get-FileHash .\azravibe-windows-x64-native-preview.zip` with the included
`.sha256` file. If they match, extract the inner ZIP into a separate folder
and run its `azra.exe` directly, if permitted by your device policy.

For VS Code, choose **Extensions: Install from VSIX** and open the included
`Azravibe.vsix`. Then run **Azravibe: Use Windows Preview** from the Command
Palette. This selects the preview in VS Code only. If you installed it in a
custom folder, set `azra.executable` to the full path printed by the installer.
To switch back, reset that setting. The extension runs saved files and shows
errors on save; the preview does not include a full language server.
