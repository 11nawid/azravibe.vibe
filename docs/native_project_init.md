# Start a project with the Windows native preview

Run `azra init [NAME]` (or `azra pkg init [NAME]`) from the directory
where you want your project. The preview defaults to `my-azra-project`
if you omit the name. Names must start with an ASCII letter or digit and
can contain up to 64 ASCII letters, digits, hyphens, and underscores.

Example:

```powershell
mkdir hello
cd hello
azra init hello
azra run main.vibe
azra build main.vibe --out hello.exe
.\hello.exe
```

This writes a starter `azra.toml` manifest and `main.vibe`. It won't
replace an existing manifest or source file. If you already have a
`main.vibe` but no manifest, it preserves the source and adds the manifest.
Dependency management is not part of this preview command.
