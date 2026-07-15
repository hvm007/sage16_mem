## =============================================================================
## flow/asic/synth_genus_abft.tcl — TT-only Genus synthesis for ABFT repair path
##
## Purpose:
##   Measure checksum + locate hardware separately from the main SAGE fabric.
##
## METHODOLOGY NOTE (2026-07-15) — why PERIOD_PS matters here more than anywhere:
##   abft_locate is a deep COMBINATIONAL chain (sum -> subtract -> COLS shift
##   compares -> mux -> subtract) driven from primary inputs at delay 0. Repair
##   is a RARE, MULTI-CYCLE event path: it does NOT have to close at the
##   fabric's compute clock. Constraining it to 2 ns (the fabric period) makes
##   Genus buy speed with area -- upsized cells, fat adder architectures -- and
##   each ROWS/COLS lands on a DIFFERENT point of its own area-delay curve, so
##   areas across sizes are not comparable and the 4x4 number is inflated.
##   Sweep PERIOD_PS and report area at a period that reflects a realistic
##   multi-cycle repair budget (the knee of the area-vs-period curve).
##
## Environment variables:
##   ROWS       row count, default 4
##   COLS       column count, default 4
##   PERIOD_PS  target period in ps, default 2000  (SWEEP THIS -- see above)
## =============================================================================

set DESIGN    syn_abft_top
set ROWS      [expr {[info exists ::env(ROWS)]      ? $::env(ROWS)      : 4}]
set COLS      [expr {[info exists ::env(COLS)]      ? $::env(COLS)      : 4}]
set PERIOD_PS [expr {[info exists ::env(PERIOD_PS)] ? $::env(PERIOD_PS) : 2000}]

set FLOW_DIR  [file normalize [file dirname [info script]]]
set RTL_DIR   [file normalize $FLOW_DIR/../../rtl]
set OUT       [file normalize $FLOW_DIR/../../reports_abft]
file mkdir $OUT

## Point NANGATE_LIB at your Nangate/FreePDK45 .lib directory.
set LIB_DIR [expr {[info exists ::env(NANGATE_LIB)] ? $::env(NANGATE_LIB) : "./lib"}]
set_db init_lib_search_path [list $LIB_DIR]
set_db library              { NangateOpenCellLibrary_typical.lib }

set TOP_SRC [file normalize $RTL_DIR/syn_abft_top.v]
set TOP_TMP [file normalize $OUT/.tmp_syn_abft_${ROWS}x${COLS}.v]
set fh_in   [open $TOP_SRC r]
set top_rtl [read $fh_in]
close $fh_in

set top_rtl [string map [list \
    "parameter ROWS   = 4," "parameter ROWS   = $ROWS," \
    "parameter COLS   = 4," "parameter COLS   = $COLS," \
] $top_rtl]

set fh_out [open $TOP_TMP w]
puts -nonewline $fh_out $top_rtl
close $fh_out

read_hdl -sv [list \
    $RTL_DIR/abft_checksum.v \
    $RTL_DIR/abft_locate.v \
    $TOP_TMP ]
elaborate $DESIGN

create_clock -name clk -period [expr {$PERIOD_PS / 1000.0}] [get_ports clk]
set_input_delay  0 -clock clk [remove_from_collection [all_inputs] [get_ports clk]]
set_output_delay 0 -clock clk [all_outputs]

## Keep the hierarchy: without this Genus auto-ungroups (it dissolved
## abft_locate at 4x4/8x8 but NOT at 16x16, so the hier reports were flat and
## the sizes were not even optimized alike). Preserving it makes every run
## decomposable into checksum vs. locate, and comparable to every other run.
set_db auto_ungroup none

set_db syn_generic_effort high
set_db syn_map_effort     high
set_db syn_opt_effort     high
syn_generic
syn_map
syn_opt

## Tag includes the period: a sweep must not overwrite itself.
set tag abft_${ROWS}x${COLS}_p${PERIOD_PS}
report_area   > $OUT/${tag}_area.rpt
report_timing > $OUT/${tag}_timing.rpt
report_power  > $OUT/${tag}_power.rpt
write_hdl     > $OUT/${tag}_netlist.v
report_area -depth 4 > $OUT/${tag}_area_hier.rpt

## One-line machine-readable summary so a sweep can be tabulated directly.
## Wrapped in catch: attribute names differ across Genus UIs, and a bad query
## here must never kill a run whose .rpt files are already written above.
set area  "NA"
set slack "NA"
catch { set area  [get_db [get_db designs $DESIGN] .area] }
if {$area eq "NA"} { catch { set area [get_attribute [get_designs $DESIGN] area] } }
catch { set slack [get_db [lindex [get_db timing_paths] 0] .slack] }
if {$slack eq "NA"} { catch { set slack [get_attribute [get_timing_paths] slack] } }
catch {
    set fh [open $OUT/abft_sweep.csv a]
    puts $fh "${ROWS}x${COLS},${PERIOD_PS},${area},${slack}"
    close $fh
}

file delete -force $TOP_TMP

puts "INFO: Genus ABFT done -> $OUT  (ROWS=${ROWS} COLS=${COLS} PERIOD=${PERIOD_PS}ps area=${area} slack=${slack})"
exit
