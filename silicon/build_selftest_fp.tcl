# Build the rev.-2 masked-decoder silicon self-test (100 MHz, no clock divider).
set part "xc7a100tcsg324-1"
set bdir [file normalize [file dirname [info script]]]
set rtl  [file normalize "$bdir/../rtl"]
create_project mdv2 "$bdir/proj_fp" -part $part -force
set_property target_language Verilog [current_project]
foreach v {sec_and_dom sec_add_dom sec_mux_dom a2b_dom cmp_geq_dom sec_abs_dom_v2 b2a_bit_dom
           masked_expand_v2 fht_stream masked_findpeaks_v2 masked_rm_decoder_v2 rm_decoder_stream} {
    add_files [list "$rtl/$v.v"]
}
add_files [list "$bdir/mdec_v2_selftest_top.v"]
add_files -fileset constrs_1 [list "$bdir/selftest.xdc" "$bdir/share_floorplan.xdc"]
set_property top mdec_v2_selftest_top [current_fileset]
create_ip -name vio -vendor xilinx.com -library ip -module_name vio_st
set_property -dict [list CONFIG.C_NUM_PROBE_IN {7} CONFIG.C_NUM_PROBE_OUT {0} \
  CONFIG.C_PROBE_IN0_WIDTH {32} CONFIG.C_PROBE_IN1_WIDTH {32} CONFIG.C_PROBE_IN2_WIDTH {32} \
  CONFIG.C_PROBE_IN3_WIDTH {32} CONFIG.C_PROBE_IN4_WIDTH {32} CONFIG.C_PROBE_IN5_WIDTH {32} \
  CONFIG.C_PROBE_IN6_WIDTH {32}] [get_ips vio_st]
generate_target all [get_ips vio_st]
launch_runs synth_1 -jobs 6
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} { error "synth failed" }
launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} { error "impl failed" }
open_run impl_1
foreach pb {pb_share0 pb_share1} { report_utilization -pblocks [get_pblocks $pb] -file "$bdir/fp_${pb}_util.rpt" }
report_timing_summary -file "$bdir/fp_timing_summary_routed.rpt"
report_utilization -hierarchical -file "$bdir/fp_util_hier_routed.rpt"
puts "FP_SELFTEST_BIT [glob -nocomplain "$bdir/proj_fp/mdv2.runs/impl_1/*.bit"]"
puts "FP_SELFTEST_WNS [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]"


