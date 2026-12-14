#!/usr/bin/env bash
# Homework 2: runs the same code-quality tools as run_metrics.sh, but
#   - writes to a chosen output folder (default: results_after/), never to results/
#     (results/ holds the "before" metrics of homework 1),
#   - has no pytest/coverage step (tests are skipped in homework 2).
# Usage (from the repository root):  ./run_metrics2.sh [package] [output-folder]
# Example:                           ./run_metrics2.sh httpie results_after

PKG="${1:-httpie}"
OUT="${2:-results_after}"

if [ "${OUT%/}" = "results" ]; then
  echo "ERROR: results/ holds the homework 1 (before) metrics - choose another output folder." >&2
  exit 1
fi

# --- sanity checks ---------------------------------------------------------
if [ ! -d "$PKG" ]; then
  echo "ERROR: folder '$PKG' not found. Run this script from the repository root." >&2
  exit 1
fi

# Activate the virtual environment if it exists and isn't active yet
if [ -z "$VIRTUAL_ENV" ] && [ -f ".venv/bin/activate" ]; then
  source .venv/bin/activate
fi

mkdir -p "$OUT/logs"
ERR_TMP="$(mktemp)"
FAILED=()

# --- helper ----------------------------------------------------------------
# run <output-file> <command...>
#   - normal output goes to <output-file>
#   - errors/warnings are shown in the terminal AND appended to <output-file>
run() {
  local out="$1"; shift
  echo ">>> $*"
  "$@" > "$out" 2> "$ERR_TMP"
  local code=$?
  if [ -s "$ERR_TMP" ]; then
    echo "    --- errors/warnings ---" >&2
    sed 's/^/    /' "$ERR_TMP" >&2
    { echo; echo "--- stderr ---"; cat "$ERR_TMP"; } >> "$out"
  fi
  if [ "$code" -ne 0 ]; then
    echo "    exit code: $code (saved to $out)"
    FAILED+=("$1 (exit $code)")
  else
    echo "    ok -> $out"
  fi
}

# --- tool versions (task 2) ------------------------------------------------
run "$OUT/tool_versions.txt" pip freeze
python3 --version >> "$OUT/tool_versions.txt"

# --- complexity (task 3) ---------------------------------------------------
run "$OUT/radon_cc.txt"    radon cc "$PKG" -s -a
run "$OUT/radon_cc.json"   radon cc "$PKG" -s -j
COLUMNS=200 run "$OUT/complexipy.txt" complexipy "$PKG"

# --- maintainability (task 4) ----------------------------------------------
run "$OUT/radon_mi.txt"    radon mi "$PKG" -s
run "$OUT/radon_mi.json"   radon mi "$PKG" -s -j
run "$OUT/radon_raw.txt"   radon raw "$PKG" -s
run "$OUT/radon_hal.txt"   radon hal "$PKG"
mapfile -t PYFILES < <(find "$PKG" -name "*.py")
run "$OUT/multimetric.json" multimetric "${PYFILES[@]}"

# --- structure, cohesion, coupling (task 5) --------------------------------
run "$OUT/cohesion.txt"       flake8 --select=H601 --cohesion-below=50 "$PKG"
run "$OUT/logs/pydeps.log"    pydeps "$PKG" --max-bacon 2 --noshow -o "$OUT/dependencies.svg"
run "$OUT/logs/pyreverse.log" pyreverse -o png -p "$PKG" -d "$OUT" "$PKG"

# --- static analysis (task 6) ----------------------------------------------
run "$OUT/pylint.txt"   pylint "$PKG"
run "$OUT/pylint.json"  pylint "$PKG" --output-format=json
run "$OUT/ruff.txt"     ruff check "$PKG"
run "$OUT/ruff.json"    ruff check "$PKG" --output-format=json
run "$OUT/bandit.txt"   bandit -r "$PKG" -f txt
run "$OUT/bandit.json"  bandit -r "$PKG" -f json

rm -f "$ERR_TMP"

# --- summary ---------------------------------------------------------------
echo
echo "Done. Results in $OUT/:"
ls -1 "$OUT"
if [ ${#FAILED[@]} -gt 0 ]; then
  echo
  echo "Non-zero exit codes (pylint/ruff/bandit/flake8 do this whenever they find issues - usually fine):"
  printf '  - %s\n' "${FAILED[@]}"
fi