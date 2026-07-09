# =============================================================================
# build_shared_pynq.tcl  -- builds the shared-fabric bitstream
#                           (control loop + host-free vision sequencer)
#
# Usage in Vivado Tcl console -- CONSOLIDATED layout with data/ split out.
#   rtl/            -> all .v (source + partner fabric)
#   data/weights/   -> CNN weight ROMs (conv1_k, conv2_k, w1, w2) -- COMMITTED
#   data/test/      -> test vectors (images.mem, labels.mem, ...)  -- gitignored
#
#   set src_dir     {C:/sage16_integrated/rtl}
#   set drone_wrap  $src_dir
#   set sage16_src  $src_dir
#   set weights_dir {C:/sage16_integrated/data/weights}
#   cd {C:/sage16_integrated}      ;# proj_dir + outputs land here
#   source {C:/sage16_integrated/rtl/build_shared_pynq.tcl}
#
# (weights_dir defaults to ../data/weights relative to $drone_wrap if unset.)
#
# Files expected in $drone_wrap  (the rtl folder):
#   -- MODIFIED from the drone build (drop-in replacements) --
#   sage16_shared_axi.v      replaces drone_axi_lite.v
#   control_top_shared.v     replaces control_top.v
#   sage16_scheduler.v       PATCHED version (race fix); replaces original
#   -- SAME as before --
#   attitude_ctrl.v
#   motor_mixer_sage16.v
#   -- NEW (vision sequencer) --
#   vision_top.v
#   sage16_vision_soc.v
#
# Files expected in $weights_dir (data/weights):
#   conv1_k.mem  conv2_k.mem  w1.mem  w2.mem   (weight ROMs, baked in at synthesis)
#
# Files expected in $sage16_src (partner's RTL, unchanged):
#   sage16_top.v, sage16_4x4_mac.v, pe.v, mod3_reduce.v, and all other .v
#
# Output (same naming convention as the drone build):
#   drone_pynq_proj/drone_pynq.runs/impl_1/design_1_wrapper.bit  -> rename sage16_shared.bit
#   drone_pynq_proj/drone_pynq.gen/.../design_1.hwh              -> rename sage16_shared.hwh
# =============================================================================

# Consolidated layout: everything is in one folder. If the caller hasn't set
# the source vars, default BOTH to the integrated rtl tree. (Keeping the two
# separate names lets the partner-file allow-list below still act as a guard
# against accidentally globbing stray .v files if the folder ever gets mixed.)
if {![info exists src_dir]}    { set src_dir {C:/sage16_integrated/rtl} }
if {![info exists sage16_src]} { set sage16_src $src_dir }
if {![info exists drone_wrap]} { set drone_wrap $src_dir }
# Weights live in data/weights (sibling of rtl). Default relative to $drone_wrap
# so it tracks wherever the tree is, but can be overridden by setting weights_dir.
if {![info exists weights_dir]} {
    set weights_dir [file normalize [file join $drone_wrap .. data weights]]
}
set proj_dir [file join [pwd] drone_pynq_proj]
set part     xc7z020clg400-1

file delete -force $proj_dir
create_project drone_pynq $proj_dir -part $part
catch { set_property board_part www.digilentinc.com:pynq-z1:part0:1.0 [current_project] }

# ---- Copy all RTL into the IP staging folder ----
set ip_dir [file join $proj_dir ip_repo drone_axi_lite]
file mkdir $ip_dir/src

# Wrapper + control files (use the shared/patched versions)
file copy -force [file join $drone_wrap sage16_shared_axi.v]   $ip_dir/src/
file copy -force [file join $drone_wrap control_top_shared.v]  $ip_dir/src/
file copy -force [file join $drone_wrap sage16_scheduler.v]    $ip_dir/src/
file copy -force [file join $drone_wrap attitude_ctrl.v]       $ip_dir/src/
file copy -force [file join $drone_wrap motor_mixer_sage16.v]  $ip_dir/src/
file copy -force [file join $drone_wrap sram_1rw_256x32.v]     $ip_dir/src/

# Vision sequencer (new)
file copy -force [file join $drone_wrap vision_top.v]          $ip_dir/src/
file copy -force [file join $drone_wrap sage16_vision_soc.v]   $ip_dir/src/

# Weight ROMs -- copied from data/weights into the IP src folder so $readmemh
# finds them next to the RTL at synthesis (the RTL still uses bare filenames).
foreach wf {conv1_k.mem conv2_k.mem w1.mem w2.mem} {
    set wsrc [file join $weights_dir $wf]
    if {![file exists $wsrc]} { error "MISSING weight file: $wsrc  (set weights_dir?)" }
    file copy -force $wsrc $ip_dir/src/
}

# Copy ONLY the specific partner fabric files this design needs. Do NOT glob the
# whole partner folder -- it contains an old parallel codebase (fake_quat,
# quat_sage16, control_top, matmul_sage16, systolic_4x4_mac, sage16_mem_top,
# old attitude_ctrl_*, partner sram, ...) whose duplicate module names shadow
# this design's modules. That collision made the packager resolve quaternion to
# fake_quat.v and drop our real attitude_ctrl.v as "unreferenced".
set partner_files {
    abft_checksum.v
    sage16_top.v
    sage16_4x4_mac.v
    pe.v
    mod3_reduce.v
}
foreach base $partner_files {
    set srcf [file join $sage16_src $base]
    if {![file exists $srcf]} { error "MISSING partner file: $srcf" }
    if {[file exists [file join $ip_dir src $base]]} {
        puts "SKIP partner copy (already staged): $base"
    } else {
        puts "COPY partner fabric file: $base"
        file copy -force $srcf $ip_dir/src/
    }
}

# Tell Vivado about all .v files
set v_files [glob [file join $ip_dir src *.v]]
add_files -norecurse -fileset sources_1 $v_files

# Register .mem files as data files so Vivado carries them through synthesis
foreach mf [glob -nocomplain [file join $ip_dir src *.mem]] {
    add_files -norecurse -fileset sources_1 $mf
    set_property file_type {Memory Initialization Files} [get_files $mf]
}

set_property top sage16_shared_axi [current_fileset]
update_compile_order -fileset sources_1

# ---- Package as IP (identical flow to the drone build) ----
ipx::package_project \
    -root_dir $ip_dir \
    -vendor user.org -library user -taxonomy /UserIP \
    -set_current true \
    -force

ipx::infer_bus_interface s_axi_aclk    xilinx.com:signal:clock:1.0 [ipx::current_core]
ipx::infer_bus_interface s_axi_aresetn xilinx.com:signal:reset:1.0 [ipx::current_core]
ipx::infer_bus_interfaces xilinx.com:interface:aximm_rtl:1.0       [ipx::current_core]
ipx::associate_bus_interfaces -busif s_axi -clock s_axi_aclk [ipx::current_core]

set_property core_revision 1 [ipx::current_core]
ipx::create_xgui_files  [ipx::current_core]
ipx::update_checksums   [ipx::current_core]
ipx::save_core          [ipx::current_core]

remove_files $v_files

set_property ip_repo_paths [file join $proj_dir ip_repo] [current_project]
update_ip_catalog

# ---- Block design (identical structure to the drone build) ----
create_bd_design design_1

create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config [list make_external "FIXED_IO, DDR" apply_board_preset "1" \
             Master "Disable" Slave "Disable"] \
    [get_bd_cells ps7]
set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP0            {1} \
    CONFIG.PCW_USE_FABRIC_INTERRUPT     {1} \
    CONFIG.PCW_IRQ_F2P_INTR             {1} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100} \
] [get_bd_cells ps7]

create_bd_cell -type ip -vlnv [get_ipdefs *sage16_shared_axi*] drone_0
apply_bd_automation -rule xilinx.com:bd_rule:axi4 \
    -config [list Master "/ps7/M_AXI_GP0" Clk "Auto"] \
    [get_bd_intf_pins drone_0/s_axi]
connect_bd_net [get_bd_pins drone_0/irq] [get_bd_pins ps7/IRQ_F2P]

regenerate_bd_layout
validate_bd_design
save_bd_design

make_wrapper -files [get_files design_1.bd] -top
add_files -norecurse \
    [get_property directory [current_project]]/drone_pynq.gen/sources_1/bd/design_1/hdl/design_1_wrapper.v
set_property top design_1_wrapper [current_fileset]

launch_runs synth_1 -jobs 4
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

puts ""
puts "Done.  Rename and copy these two files to the PYNQ board:"
puts "  [file join $proj_dir drone_pynq.runs impl_1 design_1_wrapper.bit]"
puts "    -> sage16_shared.bit"
puts "  [file join $proj_dir drone_pynq.gen sources_1 bd design_1 hw_handoff design_1.hwh]"
puts "    -> sage16_shared.hwh"
