# Azravibe native Windows preview

This x64 preview installs a prebuilt, self-hosted Azravibe compiler without Rust,
Cargo, an administrator account, or a network connection. By default it does not change
the public installer, an existing Azravibe installation, or your PATH. It does
not install the editor extension or promise feature parity with the Rust build.

## Package and install locally

Run these commands from the Azravibe checkout in PowerShell. Use a native
compiler you have built and tested. The output directory must already exist.

    .\install\package-native-preview.ps1 -Compiler .\target\azra_cli_preview.exe -OutputZip .\target\azravibe-native-preview.zip
    $azra = .\install\install-native-preview.ps1 -Package .\target\azravibe-native-preview.zip
    & $azra run .\hello.vibe

The installer checks the SHA-256 digest in the ZIP's adjacent .sha256 file before
extracting the executable. A digest detects corruption; it does not establish
the package's origin. Get both files from a trusted source. The default install
location is $env:LOCALAPPDATA\AzravibePreview\bin; pass -InstallDir to use a
different directory. If the destination already contains azra.exe, the installer
stops instead of overwriting it. To uninstall, remove the preview azra.exe.


## Upgrade or roll back an explicit test install

For a migration rehearsal, copy the older compiler to a separate test directory
as azra.exe. Close any processes using that copy before replacing it.

    $testBin = 'C:\path\to\migration-test\bin'
    .\install\install-native-preview.ps1 -InstallDir $testBin -Package .\target\azravibe-native-preview.zip -Upgrade
    & (Join-Path $testBin 'azra.exe') --version
    .\install\install-native-preview.ps1 -InstallDir $testBin -Rollback

Upgrade verifies the package before replacing anything, then saves the old
executable as azra.previous.exe beside the new one. An existing backup blocks
a second upgrade. Rollback restores the backup and keeps the displaced
preview under a separate filename. Neither mode modifies PATH, extensions,
or the public installer. Without -Upgrade or -Rollback, the installer still
refuses to replace an existing executable.

## Test before promoting the preview

    .\tools\test_windows_native_install.ps1 -Compiler .\target\azra_cli_preview.exe -ExpectVersion

The smoke test installs into a temporary directory, runs a script, builds and
launches a standalone executable, and verifies that malformed or corrupted
packages are rejected. With -ExpectVersion it also checks the version and uses a
path with spaces. Leave that switch off only when testing legacy preview binaries.
A release still needs a clean Windows x64 installation check without any Rust
toolchain, plus verification of the normal installation and update workflows.

## Create an Actions preview artifact

Maintainers can manually run the **Windows native preview** workflow in GitHub
Actions once it is available in the repository. It uses Rust to build the
reference tool and the first native seed on the runner. It then verifies
two matching generations rebuilt without Rust on PATH and reruns preview checks
on the final generation. A separate fresh Windows runner removes its
preinstalled Rust toolchain and installs the candidate ZIP into a clean
directory. It must run a project test, run a sample, and build and launch a
standalone executable before the workflow uploads the preview ZIP and checksum.
Download and extract the workflow artifact wrapper to get both files, then pass
the inner ZIP to the local preview installer above. This does not publish a
GitHub release or switch the normal installer.
