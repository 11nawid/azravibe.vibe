# Local packages in the native Windows preview

Link an Azravibe project on disk, without a registry or Rust:

```powershell
azra pkg add maths --path '../Math library'
azra pkg install
azra pkg tree
```

The linked directory needs an `azra.toml` with a package name, version and
optional entry file (default: `main.vibe`). `pkg add` adds an entry under
`[dependencies]` without replacing existing entries or other sections:

```toml
[dependencies]
maths = { path = "../Math library" }
```

Import the package entry with `use "maths"`, or a file inside the package
with `use "maths/helpers"`. A normal file import takes precedence. The
native preview locates dependencies from the nearest `azra.toml` above the
importing file. Run, check, test and build use the same resolver.

`pkg install` validates direct local links and records their declared paths
and current versions in `azra.lock`. The links are live; files are not copied
and the lockfile is a record, not a content pin. For versioned snapshots, see the [offline registry](native_package_registry.md).
The preview does not fetch remote packages or write a transitive lockfile. Re-run
`pkg install` after moving or updating a package. Use the Rust package manager
for features outside this preview.

To remove a direct dependency, use `azra pkg remove maths`, then run
`azra pkg install` to refresh the lockfile. Removal only changes the
project manifest; it does not delete a linked library or a registry snapshot.
