#!/usr/bin/env bash
set -euo pipefail

# Run from repo root: ~/sage16_mem
REPO_ROOT="${1:-$PWD}"
FLOW_TCL="$REPO_ROOT/flow/asic/synth_genus.tcl"
REPORT_DIR="$REPO_ROOT/reports_asic"
LOG_ROOT="$REPORT_DIR/logs_ablation_tt_$(date +%Y%m%d_%H%M%S)"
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
  for MODE in rail_only residue_only; do
    case "$MODE" in
      rail_only)
        RAIL_CHECK_EN=1
        PE_CHECK_EN=0
        ;;
      residue_only)
        RAIL_CHECK_EN=0
        PE_CHECK_EN=1
        ;;
      *)
        echo "Unknown mode: $MODE" >&2
        exit 1
        ;;
    esac

    LOGFILE="$LOG_ROOT/genus_${N}x${N}_${MODE}.log"
    echo "=== Running SIZE=${N} MODE=${MODE} PERIOD_PS=${PERIOD_PS} ==="
    SIZE="$N" GEN_CHECK=1 RAIL_CHECK_EN="$RAIL_CHECK_EN" PE_CHECK_EN="$PE_CHECK_EN" PERIOD_PS="$PERIOD_PS" \
      genus -batch -files "$FLOW_TCL" -log "$LOGFILE"
    echo "=== Done SIZE=${N} MODE=${MODE} ==="
    echo
  done
done

echo "All ablation runs completed."
echo "Reports are under: $REPORT_DIR"
echo "Logs are under   : $LOG_ROOT"
