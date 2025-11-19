# Java vs GraalVM Native Image — Startup & First-Work Performance Test

This tiny project helps you compare JVM execution vs GraalVM Native Image for a simple, CPU-bound task. The app prints timing checkpoints and performs a small prime-number computation to simulate “first useful work”.

The goal is to measure:
- Time until `main()` is invoked (JVM startup overhead)
- Time until computation begins (time to first useful work)
- Total process lifetime

The application source is in `src/StartupTestApp.java` and prints a short timing report on every run.

---

## Prerequisites

Choose one of the two approaches below depending on the test you want to run.

- Common
  - A POSIX shell (macOS/Linux) or PowerShell (Windows)
  - Optional but recommended: [`hyperfine`](https://github.com/sharkdp/hyperfine) for stable, repeated benchmarking

- JVM path
  - Any JDK 11+ (Temurin/Adoptium, Oracle, Zulu, etc.)
  - Commands: `javac`, `java`

- GraalVM Native Image path
  - Install a recent GraalVM distribution (e.g., GraalVM for JDK 21)
  - Ensure the `native-image` tool is installed/enabled. In many distributions it’s already included; otherwise run:
    - SDKMAN: `gu install native-image`
    - Homebrew (macOS): `brew install graalvm-jdk` (already includes native-image)
  - Ensure your shell uses that GraalVM (`JAVA_HOME` pointing to GraalVM, and `PATH` includes `$JAVA_HOME/bin`).

---

## Quick: One-command comparison script

A helper script is included to build, run, and time both the JVM and (optionally) a GraalVM Native Image version.

Usage:

```bash
# From project root
bash src/resources/test-compiler-speed.sh [NUM_RUNS]
# Example: 10 runs
bash src/resources/test-compiler-speed.sh 10
```

What it does:
- Compiles `src/StartupTestApp.java` into `./out`
- Runs the JVM version `NUM_RUNS` times with `-cp ./out`
- If `native-image` is available (via `GRAALVM_HOME`, `JAVA_HOME` pointing to GraalVM, or PATH), builds `./out/startup-test` and runs it `NUM_RUNS` times
- Writes a CSV with per-run timing results into `./results/results-YYYY-MM-DD_HH-MM-SS.csv`
- If `python3` with `matplotlib` is available, also writes a PNG graph into `./results/results-YYYY-MM-DD_HH-MM-SS.png`
- Prints the CSV (and PNG, if generated) paths at the end

Environment overrides (optional):
- `JAVA_CMD`, `JAVAC_CMD`, `NATIVE_IMAGE_CMD` can be set to explicit binaries
- `GRAALVM_HOME` or `JAVA_HOME` can be used to locate `native-image`

Notes:
- Requires a JDK (javac/java) for JVM tests.
- GraalVM and `native-image` are needed only for the native part; if missing, the script will skip native-image tests.
- The script suppresses application stdout during timing to keep logs concise; the program still runs normally.

---

## Build & Run on the JVM

1) Compile

```bash
# From project root
rm -rf out && mkdir -p out
javac -d out src/StartupTestApp.java
```

2) Run and see the timing report

```bash
java -cp out StartupTestApp
```

You’ll see output similar to:

```
--- Application Started ---
Initializing system... running computation.
Found 78498 primes.
Computation took: 120 ms
--- Timing Results ---
Time until main() execution:   30 ms (Classic JVM overhead)
**Time to start work:** 35 ms
Total execution time:          180 ms
--- Application Finished ---
```

3) Measure repeatedly

- macOS/Linux (simple):

```bash
/usr/bin/time -lp java -cp out StartupTestApp
```

- Windows PowerShell (simple):

```powershell
Measure-Command { java -cp out StartupTestApp } | Select-Object TotalMilliseconds
```

- Recommended (all platforms via hyperfine):

```bash
hyperfine -w 5 -r 25 "java -cp out StartupTestApp"
```

`-w` adds warmup runs; `-r` sets number of measured runs.

---

## Build a GraalVM Native Executable

1) Ensure you’re using GraalVM in your shell

```bash
java -version
# Should print something like: GraalVM ...
```

2) Compile Java bytecode (class files)

```bash
rm -rf out && mkdir -p out
javac -d out src/StartupTestApp.java
```

3) Build the native image

```bash
# Name the binary 'startup-test' (no fallback to JVM)
native-image \
  --no-fallback \
  -H:Name=startup-test \
  -cp out StartupTestApp
```

Notes:
- This project has no external dependencies, so `-cp out` is sufficient.
- The first native build can take a while because GraalVM performs ahead-of-time analysis.

4) Run and measure

```bash
./startup-test
```

- macOS/Linux (simple):

```bash
/usr/bin/time -lp ./startup-test
```

- Windows PowerShell (from Git Bash or PowerShell):

```powershell
Measure-Command { .\startup-test.exe } | Select-Object TotalMilliseconds
```

- Recommended (hyperfine):

```bash
hyperfine -w 5 -r 50 "./startup-test"
```

The native image should generally exhibit lower startup latency and lower RSS but may have different peak throughput characteristics than a JIT’d JVM.

---

## What to Record

For a fair comparison, capture at least:
- JVM command, version (`java -version`), OS and CPU model
- Native image command, version (`native-image --version`), OS and CPU model
- For each: median runtime (from hyperfine), min/max, standard deviation
- The application’s internal timing lines:
  - `Time until main()`
  - `Time to start work`
  - `Total execution time`

Consider placing results into a table like:

| Mode | Version | Median (ms) | Mean ± SD (ms) | Notes |
|------|---------|-------------|----------------|-------|
| JVM  | Temurin 21 | 180 | 182 ± 8 | macOS M2, unplugged |
| Native | GraalVM 21 | 22 | 23 ± 2 | Same host |

---

## Benchmarking Tips

- Close background apps; keep the machine idle and plugged in.
- Use the same CPU governor across runs (e.g., `performance` on Linux).
- Run many iterations (`-r 25` to `-r 100`) and use warmups (`-w`).
- Pin to a single core for startup-sensitive tests (advanced):
  - Linux: `taskset -c 0 command`
  - macOS: `CPUPIN=0 command` via `cpulimit` or `pspin` (community tools)
- Keep I/O minimal; this app is CPU-bound.
- Reboot between large test batches if you suspect thermal or frequency drift.

---

## Troubleshooting

- `native-image: command not found`
  - Ensure GraalVM is installed and on PATH; try `gu install native-image`.
- macOS security blocks execution
  - Run `xattr -dr com.apple.quarantine ./startup-test` once, or allow in System Settings.
- Windows .exe not found after build
  - The binary will be `startup-test.exe` on Windows; ensure you’re in the project root when running.
- Class not found during native-image
  - Make sure `javac -d out src/StartupTestApp.java` succeeded and that you pass `-cp out` and the main class `StartupTestApp`.

---

## Repository Layout

```
.
├── README.md                       # This guide
├── src/
│   ├── StartupTestApp.java         # Test app printing timing checkpoints
│   └── resources/
│       └── test-compiler-speed.sh  # Helper script to build & benchmark JVM vs Native Image
└── out/                            # Build output (created by scripts/commands)
```

Only files relevant for the performance test are kept in the repository.
