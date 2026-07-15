## =============================================================================
## flow/asic/synth_genus.tcl  —  TT-only Genus scaling sweep for SAGE-16
##
## Purpose:
##   Run SAGE fabric-only ASIC synthesis for 4x4 / 8x8 / 16x16 at both
##   GEN_CHECK=0 and GEN_CHECK=1 using one consistent TT library family.
##
## Methodology:
##   - TT only: NangateOpenCellLibrary_typical.lib
##   - SRAM blackboxed with a local stub (logic-only area/power/timing)
##   - explicit reg-to-reg timing report
##   - no Genus parameter override tricks; instead patch ROWS/COLS/GEN_CHECK into
##     a temporary top RTL copy before read_hdl, since the local Genus build was
##     fragile with elaborate -parameters.
##
## Environment variables:
##   SIZE            array dimension, default 4
##   GEN_CHECK       legacy umbrella reliability enable, default 1
##   RAIL_CHECK_EN   explicit rail-check enable override
##   PE_CHECK_EN     explicit PE residue-check enable override
##   PERIOD_PS       target period in ps, default 2000
##
## Output tags:
##   legacy path: reports_asic/sage16_<N>x<N>_gc<GC>_{...}.rpt
##   split path : reports_asic/sage16_<N>x<N>_<mode>_{...}.rpt
## =============================================================================

# ---- knobs ----
set DESIGN     sage16_4x4_mac
set N          [expr {[info exists ::env(SIZE)]      ? $::env(SIZE)      : 4}]
set GEN_CHECK  [expr {[info exists ::env(GEN_CHECK)] ? $::env(GEN_CHECK) : 1}]
set HAS_SPLIT  [expr {[info exists ::env(RAIL_CHECK_EN)] || [info exists ::env(PE_CHECK_EN)]}]
set RAIL_CHECK [expr {[info exists ::env(RAIL_CHECK_EN)] ? $::env(RAIL_CHECK_EN) : $GEN_CHECK}]
set PE_CHECK   [expr {[info exists ::env(PE_CHECK_EN)]   ? $::env(PE_CHECK_EN)   : $GEN_CHECK}]
set PERIOD_PS  [expr {[info exists ::env(PERIOD_PS)] ? $::env(PERIOD_PS) : 2000}]

set FLOW_DIR   [file normalize [file dirname [info script]]]
set RTL_DIR    [file normalize $FLOW_DIR/../../rtl]
set OUT        [file normalize $FLOW_DIR/../../reports_asic]
set SRAM_BB    [file normalize $FLOW_DIR/sram_1rw_256x32_bb.v]
file mkdir $OUT

# ---- TT standard-cell library ----
## Point NANGATE_LIB at your Nangate/FreePDK45 .lib directory.
set LIB_DIR [expr {[info exists ::env(NANGATE_LIB)] ? $::env(NANGATE_LIB) : "./lib"}]
set_db init_lib_search_path [list $LIB_DIR]
set_db library              { NangateOpenCellLibrary_typical.lib }

# ---- patch top RTL defaults into a temp copy (robust vs Genus parameter bugs) ----
set TOP_SRC [file normalize $RTL_DIR/sage16_4x4_mac.v]
set TOP_TMP [file normalize $OUT/.tmp_sage16_${N}x${N}_gc${GEN_CHECK}.v]
set fh_in  [open $TOP_SRC r]
set top_rtl [read $fh_in]
close $fh_in

set top_rtl [string map [list \
    "parameter ROWS     = 4,"       "parameter ROWS     = $N," \
    "parameter COLS     = 4,"       "parameter COLS     = $N," \
    "parameter GEN_CHECK = 1,"      "parameter GEN_CHECK = $GEN_CHECK," \
    "parameter GEN_CHECK = 0,"      "parameter GEN_CHECK = $GEN_CHECK," \
    "parameter RAIL_CHECK_EN = GEN_CHECK," "parameter RAIL_CHECK_EN = $RAIL_CHECK," \
    "parameter PE_CHECK_EN   = GEN_CHECK," "parameter PE_CHECK_EN   = $PE_CHECK," \
] $top_rtl]

set fh_out [open $TOP_TMP w]
puts -nonewline $fh_out $top_rtl
close $fh_out

# ---- read + elaborate RTL ----
read_hdl -sv [list \
    $RTL_DIR/mod3_reduce.v \
    $RTL_DIR/mod7_reduce.v \
    $RTL_DIR/pe.v \
    $TOP_TMP ]

# Read SRAM as a true blackbox stub so Genus does NOT synthesize memory
read_hdl -sv $SRAM_BB
elaborate $DESIGN

# ---- constraints ----
create_clock -name clk -period [expr {$PERIOD_PS / 1000.0}] [get_ports clk]
set_input_delay  0 -clock clk [remove_from_collection [all_inputs] [get_ports clk]]
set_output_delay 0 -clock clk [all_outputs]

# ---- synthesis ----
set_db syn_generic_effort high
set_db syn_map_effort     high
set_db syn_opt_effort     high
syn_generic
syn_map
syn_opt

# ---- reports ----
if {$HAS_SPLIT} {
    if {$RAIL_CHECK && $PE_CHECK} {
        set mode_tag full
    } elseif {!$RAIL_CHECK && !$PE_CHECK} {
        set mode_tag base
    } elseif {$RAIL_CHECK && !$PE_CHECK} {
        set mode_tag rail_only
    } else {
        set mode_tag residue_only
    }
    set tag sage16_${N}x${N}_${mode_tag}
} else {
    set tag sage16_${N}x${N}_gc${GEN_CHECK}
}
report_area   > $OUT/${tag}_area.rpt
report_timing > $OUT/${tag}_timing.rpt
report_timing -from [all_registers] -to [all_registers] -max_paths 10 \
             > $OUT/${tag}_timing_reg2reg.rpt
report_power  > $OUT/${tag}_power.rpt
write_hdl     > $OUT/${tag}_netlist.v
report_area -depth 4 > $OUT/${tag}_area_hier.rpt

file delete -force $TOP_TMP

puts "INFO: Genus done -> $OUT  (DESIGN=$DESIGN SIZE=${N}x${N} GEN_CHECK=$GEN_CHECK RAIL_CHECK=$RAIL_CHECK PE_CHECK=$PE_CHECK PERIOD=${PERIOD_PS}ps)"
exit
