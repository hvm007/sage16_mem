#!/usr/bin/env bash
set -euo pipefail

# Run from repo root: ~/sage16_mem
REPO_ROOT="${1:-$PWD}"
FLOW_TCL="$REPO_ROOT/flow/asic/synth_genus.tcl"
REPORT_DIR="$REPO_ROOT/reports_asic"
LOG_ROOT="$REPORT_DIR/logs_scaling_tt_$(date +%Y%m%d_%H%M%S)"

export GENUSHOME="${GENUSHOME:-/opt/cadence/GENUS211}"
# Set to your Cadence license server, e.g. export LM_LICENSE_FILE=PORT@HOST
export LM_LICENSE_FILE="${LM_LICENSE_FILE:?set LM_LICENSE_FILE to your Cadence license server}"
export PATH="$GENUSHOME/bin:$PATH"
unset LD_PRELOAD || true

mkdir -p "$LOG_ROOT"

echo "Repo root : $REPO_ROOT"
echo "Flow TCL  : $FLOW_TCL"
echo "Reports   : $REPORT_DIR"
echo "Logs      : $LOG_ROOT"
echo

for N in 4 8 16; do
  for GC in 0 1; do
    LOGFILE="$LOG_ROOT/genus_${N}x${N}_gc${GC}.log"
    echo "=== Running SIZE=${N} GEN_CHECK=${GC} PERIOD_PS=2000 ==="
    SIZE="$N" GEN_CHECK="$GC" PERIOD_PS=2000 \
      genus -batch -files "$FLOW_TCL" -log "$LOGFILE"
    echo "=== Done SIZE=${N} GEN_CHECK=${GC} ==="
    echo
  done
done

echo "All runs completed."
echo "Reports are under: $REPORT_DIR"
echo "Logs are under   : $LOG_ROOT"
