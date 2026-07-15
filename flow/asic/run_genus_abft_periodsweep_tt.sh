#!/usr/bin/env bash
# =============================================================================
# run_genus_abft_periodsweep_tt.sh — area-vs-period sweep for the ABFT repair path
#
# WHY THIS EXISTS (2026-07-15):
#   The first ABFT runs were all constrained to 2 ns — the FABRIC's compute
#   period. But repair is a rare, MULTI-CYCLE event path: the checksum/locate
#   chain does not have to close at the compute clock. At 2 ns Genus buys speed
#   with area (upsized cells, fat adders), each size lands on a different point
#   of its own area-delay curve, and the areas are neither comparable nor
#   representative. Result: 4x4=33,977 / 8x8=131,542 / 16x16=192,786 — 3.9x then
#   1.5x, which no O(N)+O(N^2) model explains.
#
#   This sweeps PERIOD_PS to find the KNEE of the area-vs-period curve: the
#   point past which relaxing the clock stops buying area back. That knee is the
#   ABFT's real cost, and the repair latency in fabric cycles is then just
#   ceil(knee_period / fabric_period).
#
# USAGE
#   Phase 1 (do this first — the design point, ~6 quick runs):
#       SIZES="4" ./run_genus_abft_periodsweep_tt.sh /path/to/sage16_mem
#   Phase 2 (after picking the knee period from phase 1):
#       SIZES="4 8 16" PERIODS="<knee>" ./run_genus_abft_periodsweep_tt.sh /path/to/sage16_mem
#
#   Results accumulate in reports_abft/abft_sweep.csv as
#       <ROWSxCOLS>,<period_ps>,<area_um2>,<slack_ps>
# =============================================================================
set -euo pipefail

REPO_ROOT="${1:-$PWD}"
FLOW_TCL="$REPO_ROOT/flow/asic/synth_genus_abft.tcl"
REPORT_DIR="$REPO_ROOT/reports_abft"
LOG_ROOT="$REPORT_DIR/logs_abft_psweep_$(date +%Y%m%d_%H%M%S)"

# Phase 1 default: the 4x4 design point across a wide period range.
SIZES="${SIZES:-4}"
PERIODS="${PERIODS:-2000 3000 4000 6000 8000 12000}"

export GENUSHOME="${GENUSHOME:-/opt/cadence/GENUS211}"
# Set to your Cadence license server, e.g. export LM_LICENSE_FILE=PORT@HOST
export LM_LICENSE_FILE="${LM_LICENSE_FILE:?set LM_LICENSE_FILE to your Cadence license server}"
export PATH="$GENUSHOME/bin:$PATH"
unset LD_PRELOAD || true

mkdir -p "$LOG_ROOT"

echo "Repo root : $REPO_ROOT"
echo "Reports   : $REPORT_DIR"
echo "Logs      : $LOG_ROOT"
echo "Sizes     : $SIZES"
echo "Periods   : $PERIODS ps"
echo

for N in $SIZES; do
  for P in $PERIODS; do
    LOGFILE="$LOG_ROOT/genus_abft_${N}x${N}_p${P}.log"
    echo "=== ABFT ROWS=${N} COLS=${N} PERIOD_PS=${P} ==="
    ROWS="$N" COLS="$N" PERIOD_PS="$P" \
      genus -batch -files "$FLOW_TCL" -log "$LOGFILE"
    echo
  done
done

echo "All runs done."
echo
echo "===================== area vs period ====================="
printf "%-8s %-10s %-14s %-14s\n" "size" "period_ps" "area_um2" "worst_path"
# Parse the .rpt files directly -- they are always written, whatever the
# in-tcl attribute query did.
for N in $SIZES; do
  for P in $PERIODS; do
    A="$REPORT_DIR/abft_${N}x${N}_p${P}_area.rpt"
    T="$REPORT_DIR/abft_${N}x${N}_p${P}_timing.rpt"
    [ -f "$A" ] || continue
    area=$(awk '/^syn_abft_top[ \t]+[0-9]/ {print $3; exit}' "$A")
    slk=$(grep -m1 -o "MET ([0-9-]* ps)\|VIOLATED ([0-9-]* ps)" "$T" 2>/dev/null || echo "?")
    printf "%-8s %-10s %-14s %-14s\n" "${N}x${N}" "$P" "${area:-?}" "${slk:-?}"
  done
done
echo "=========================================================="
echo "Pick the KNEE: the largest period past which area stops dropping."
echo "Then re-run phase 2 at that period for 8x8 and 16x16."
