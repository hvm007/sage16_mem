#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="${1:-$PWD}"
FLOW_TCL="$REPO_ROOT/flow/asic/synth_genus_abft.tcl"
REPORT_DIR="$REPO_ROOT/reports_abft"
LOG_ROOT="$REPORT_DIR/logs_abft_tt_$(date +%Y%m%d_%H%M%S)"
PERIOD_PS="${PERIOD_PS:-2000}"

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
echo "Period    : ${PERIOD_PS} ps"
echo

for N in 4 8 16; do
  LOGFILE="$LOG_ROOT/genus_abft_${N}x${N}.log"
  echo "=== Running ABFT ROWS=${N} COLS=${N} PERIOD_PS=${PERIOD_PS} ==="
  ROWS="$N" COLS="$N" PERIOD_PS="$PERIOD_PS" \
    genus -batch -files "$FLOW_TCL" -log "$LOGFILE"
  echo "=== Done ABFT ROWS=${N} COLS=${N} ==="
  echo
done

echo "All ABFT runs completed."
echo "Reports are under: $REPORT_DIR"
echo "Logs are under   : $LOG_ROOT"
