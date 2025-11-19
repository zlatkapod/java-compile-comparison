#!/usr/bin/env bash
set -euo pipefail

# Small helper script to compare JVM vs GraalVM Native Image startup/first-work times.
# It will:
#  - Compile src/StartupTestApp.java into ./out
#  - Run the JVM version multiple times with -cp ./out
#  - If available, build a native image into ./out/startup-test and run it multiple times
#
# Usage:
#   bash src/resources/test-compiler-speed.sh [NUM_RUNS]
#
# Notes:
#  - Requires a JDK (javac/java) on PATH for the JVM run.
#  - For the native image part, you need GraalVM's native-image available (via GRAALVM_HOME, JAVA_HOME if Graal, or PATH).

NUM_RUNS=${1:-5}
CLASS_NAME="StartupTestApp"

# Resolve project root (this script lives in project/src/resources/)
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
SRC_FILE="$PROJECT_ROOT/src/$CLASS_NAME.java"
OUT_DIR="$PROJECT_ROOT/out"
JVM_CP="$OUT_DIR"
NATIVE_BIN="$OUT_DIR/startup-test"

# Results setup
TIMESTAMP="$(date +%Y-%m-%d_%H-%M-%S)"
RESULTS_DIR="$PROJECT_ROOT/results"
CSV_FILE="$RESULTS_DIR/results-$TIMESTAMP.csv"
GRAPH_FILE="$RESULTS_DIR/results-$TIMESTAMP.png"

# Tool discovery
JAVA_CMD="${JAVA_CMD:-}"
JAVAC_CMD="${JAVAC_CMD:-}"
NATIVE_IMAGE_CMD="${NATIVE_IMAGE_CMD:-}"

# Prefer explicit env vars; otherwise find on PATH
if [[ -z "${JAVA_CMD}" ]]; then
  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/java" ]]; then
    JAVA_CMD="$JAVA_HOME/bin/java"
  else
    JAVA_CMD="$(command -v java || true)"
  fi
fi
if [[ -z "${JAVAC_CMD}" ]]; then
  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/javac" ]]; then
    JAVAC_CMD="$JAVA_HOME/bin/javac"
  else
    JAVAC_CMD="$(command -v javac || true)"
  fi
fi

# native-image: try GRAALVM_HOME, then JAVA_HOME, then PATH
if [[ -z "${NATIVE_IMAGE_CMD}" ]]; then
  if [[ -n "${GRAALVM_HOME:-}" && -x "$GRAALVM_HOME/bin/native-image" ]]; then
    NATIVE_IMAGE_CMD="$GRAALVM_HOME/bin/native-image"
  elif [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/native-image" ]]; then
    NATIVE_IMAGE_CMD="$JAVA_HOME/bin/native-image"
  else
    NATIVE_IMAGE_CMD="$(command -v native-image || true)"
  fi
fi

# Sanity checks
if [[ -z "$JAVA_CMD" || ! -x "$JAVA_CMD" ]]; then
  echo "Error: 'java' not found. Ensure a JDK is installed and JAVA_HOME/PATH is set." >&2
  exit 1
fi
if [[ -z "$JAVAC_CMD" || ! -x "$JAVAC_CMD" ]]; then
  echo "Error: 'javac' not found. Ensure a JDK is installed and JAVA_HOME/PATH is set." >&2
  exit 1
fi

# Prepare output and results directories
mkdir -p "$OUT_DIR"
mkdir -p "$RESULTS_DIR"

# Capture toolchain versions
JAVA_VERSION_STR="$($JAVA_CMD -version 2>&1 | head -n1)"
NATIVE_IMAGE_VERSION_STR=""
if [[ -n "$NATIVE_IMAGE_CMD" && -x "$NATIVE_IMAGE_CMD" ]]; then
  NATIVE_IMAGE_VERSION_STR="$($NATIVE_IMAGE_CMD --version 2>&1 | head -n1)"
fi

# Initialize CSV file
if [[ ! -f "$CSV_FILE" ]]; then
  echo "timestamp,run_count,mode,run_index,real_seconds,java_version,native_image_version" > "$CSV_FILE"
fi

# Simple timing function using bash builtin 'time'
measure_time() {
  local cmd_output
  local elapsed
  # Use builtin time with TIMEFORMAT to capture seconds
  TIMEFORMAT=%R
  elapsed=$( { time "$@" >/dev/null 2>&1; } 2>&1 ) || true
  # echo elapsed seconds
  echo "$elapsed"
}

# Compile sources
echo "Compiling $SRC_FILE -> $OUT_DIR"
"$JAVAC_CMD" -d "$OUT_DIR" "$SRC_FILE"

# JVM test
echo "=========================================================="
echo "TEST 1: Standard JVM (JIT) - Startup & First-Work"
echo "=========================================================="
echo "Using JVM: $JAVA_VERSION_STR"
echo "Running JVM ($NUM_RUNS times)..."
for i in $(seq 1 "$NUM_RUNS"); do
  echo "--- JVM Run $i ---"
  real_secs=$(measure_time "$JAVA_CMD" -cp "$JVM_CP" "$CLASS_NAME")
  echo "real(s): $real_secs"
  echo "$TIMESTAMP,$NUM_RUNS,JVM,$i,$real_secs,\"$JAVA_VERSION_STR\",\"$NATIVE_IMAGE_VERSION_STR\"" >> "$CSV_FILE"
  echo ""
done

# Native image test (optional)
if [[ -n "$NATIVE_IMAGE_CMD" && -x "$NATIVE_IMAGE_CMD" ]]; then
  echo "=========================================================="
  echo "TEST 2: GraalVM Native Image (AOT) - Instant Startup"
  echo "=========================================================="
  echo "Building Native Image... (this can take a while on first run)"
  # Build to OUT_DIR with fixed name using stable -o flag
  "$NATIVE_IMAGE_CMD" \
    --no-fallback \
    -o "$NATIVE_BIN" \
    -cp "$JVM_CP" "$CLASS_NAME"

  echo "Running Native Image ($NUM_RUNS times)..."
  for i in $(seq 1 "$NUM_RUNS"); do
    echo "--- AOT Run $i ---"
    real_secs=$(measure_time "$NATIVE_BIN")
    echo "real(s): $real_secs"
    echo "$TIMESTAMP,$NUM_RUNS,AOT,$i,$real_secs,\"$JAVA_VERSION_STR\",\"$NATIVE_IMAGE_VERSION_STR\"" >> "$CSV_FILE"
    echo ""
  done
else
  echo "[WARN] GraalVM 'native-image' not found. Skipping native image test."
  echo "       To enable it, install GraalVM and ensure 'native-image' is on PATH or set GRAALVM_HOME."
fi

# Optional graph generation if python3 + matplotlib are available
if command -v python3 >/dev/null 2>&1; then
  if python3 -c "import matplotlib" >/dev/null 2>&1; then
    python3 - <<PYCODE
import csv
import sys
from collections import defaultdict
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

csv_path = r"$CSV_FILE"
out_png = r"$GRAPH_FILE"
timestamp = r"$TIMESTAMP"

runs = defaultdict(list)  # mode -> list of (index, seconds)
with open(csv_path, newline='') as f:
    reader = csv.DictReader(f)
    for row in reader:
        if row['timestamp'] != timestamp:
            continue
        try:
            idx = int(row['run_index'])
            sec = float(row['real_seconds'])
        except ValueError:
            continue
        runs[row['mode']].append((idx, sec))

plt.figure(figsize=(8,4.5))
for mode, data in sorted(runs.items()):
    data.sort()
    xs = [i for i,_ in data]
    ys = [s for _,s in data]
    plt.plot(xs, ys, marker='o', label=mode)

plt.title('Startup timing per run')
plt.xlabel('Run index')
plt.ylabel('Real time (s)')
plt.grid(True, alpha=0.3)
plt.legend()
plt.tight_layout()
plt.savefig(out_png)
print(out_png)
PYCODE
    GRAPH_OK=true
  else
    GRAPH_OK=false
  fi
else
  GRAPH_OK=false
fi

echo "=========================================================="
echo "TESTING COMPLETE"
echo "Results CSV: $CSV_FILE"
if [[ "${GRAPH_OK:-false}" == "true" ]]; then
  echo "Graph PNG:  $GRAPH_FILE"
else
  echo "Graph PNG:  not generated (install python3 + matplotlib to enable)"
fi

echo "Compare the recorded 'real' times across JVM and Native runs in the CSV/graph."