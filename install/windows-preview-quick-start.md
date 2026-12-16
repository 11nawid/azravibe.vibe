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

Newer builds also offer an opt-in persistent setting: run
`azra setup-path --dry-run` to see the folder it would append, or
`azra setup-path` to add it to your Windows user PATH. The regular preview
installer does not run this command, and adding the folder does not replace
an earlier Azravibe entry.

### Try it without running an installer script

If your computer blocks PowerShell scripts or does not have PowerShell 7,
you can use the ZIP directly, if your device allows the executable.
Open the built-in Windows PowerShell in the extracted download folder
and paste these commands. No security settings or PATH entries are changed.

```powershell
$zip = '.\azravibe-windows-x64-native-preview.zip'
$expected = (Get-Content -LiteralPath "$zip.sha256" -Raw).Trim()
if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ine $expected) {
    throw 'Checksum mismatch. Do not use this download.'
}
Expand-Archive -LiteralPath $zip -DestinationPath '.\Azravibe-portable'
.\Azravibe-portable\azra.exe --version
```

Choose a new folder name if `Azravibe-portable` already exists.

If your preview lists `setup-vscode` in `azra --help`, you can run
`azra setup-vscode` instead of installing the VSIX. It installs the bundled
extension offline into VS Code profiles that already exist. Restart VS Code
afterward; this command does not select a compiler or edit your editor settings.

Alternatively, choose **Extensions: Install from VSIX** and open the included
`Azravibe.vsix`. Then run **Azravibe: Use Windows Preview** from the Command
Palette. This selects the preview in VS Code only. If you installed it in a
custom folder, set `azra.executable` to the full path printed by the installer.
To switch back, reset that setting. The extension runs saved files and can
show errors while typing in a trusted workspace with a compatible compiler.
Older builds still show errors on save. The preview does not include a full
language server.
