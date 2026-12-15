# Benchmark the Windows compilers

From the repository root, compare the self-hosted Windows CLI against the
Rust-backed Azravibe CLI:

```powershell
pwsh -NoProfile -File tools/benchmark_windows_cli.ps1 -NativeAzra target/azra.exe
```

The script uses independent fixtures, warms both binaries, alternates their
order, and verifies program output. Times are medians and include process
startup. `--version` measures startup; `check` measures front-end work plus
startup; `run` includes parsing and interpreted execution. `-Workload 'Compile*'`
selects just the check workload. Pass `-BaselineAzra` to compare two native builds.

In one five-trial Windows comparison, startup was 429 vs 35 ms, check was
572 vs 38 ms, and the self-hosted interpreter took 6,052 vs 75 ms for the
arithmetic loop and 5,193 vs 75 ms for calls. These are end-to-end CLI timings
on one machine, not the speed of native standalone executables.

Skipping the diagnostic character scanner on lines with neither quotes nor
comment markers improved the 400-statement check from 1,281 to 1,204 ms
(about 6%) in a separate, interleaved 13-trial before/after run. Do not mix
absolute timings from different runs. It did not address the bigger cost in
`azra run`, whose Azravibe interpreter runs inside the native CLI's VM.

For a separate arithmetic comparison between a standalone Azravibe executable
and optimized Rust source, use `tools/benchmark_native.ps1`. This requires
`rustc` only for the comparison, not to run Azravibe.
