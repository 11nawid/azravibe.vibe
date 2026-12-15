# Offline package registry in the native Windows preview

The registry stores immutable source snapshots on your computer. It does not
upload anything or use a network service. By default it lives at
`.azra/registry` in the current project. Set `AZRA_REGISTRY` to an absolute
directory to share a registry between projects. Its parent directory must
already exist.

From the consuming project:

```powershell
azra pkg publish ../my-math-package
azra pkg list
azra pkg add math@^1.2.0
azra pkg install
azra pkg tree
```

The package directory needs an `azra.toml` with name, version and optional
entry point. For the example its name must be `math`. Publish copies the
manifest and `.vibe` modules (including subdirectories), not build outputs.
It skips junctions and symlinks and refuses to overwrite a published version.
Edit the source and publish with a new version when you have changes.

Use `use "math"` or `use "math/helpers"` in the consuming project. Run,
check, test, and build resolve the version in `azra.lock`, not the newest
available copy. `azra pkg install` keeps a compatible existing lock, while
`azra pkg install --update` selects the highest matching version again.

Supported selectors for stable three-part versions:

- `1.2.3` or `=1.2.3`: that exact version.
- `~1.2.3`: at least 1.2.3, within the same major and minor.
- `^1.2.3`: at least 1.2.3, below the next major. For zero-major versions,
  `^0.2.3` stays within 0.2; `^0.0.3` stays at exactly 0.0.3.
- `*` or no selector: the highest stable version.

The native preview supports direct dependencies only. It does not publish
packages with dependencies, fetch remote packages, sign snapshots, or
support prereleases and compound ranges. Local path dependencies remain live
links; a registry dependency is a snapshot. Keep the same registry when
reusing a lockfile. Use the native preview's commands with its lockfile;
the Rust package manager uses a different registry layout.
