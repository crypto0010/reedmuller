# Uniform out-of-context implementation of one decoder variant.
# vivado -mode batch -source ooc_timing.tcl -tclargs <DEFINE> <period_ns> <tag>
set def    [lindex $argv 0]
set period [lindex $argv 1]
set tag    [lindex $argv 2]
set part   xc7a100tcsg324-1
set here   [file normalize [file dirname [info script]]]
set rtl    [file normalize "$here/../rtl"]
set out    "$here/out_$tag"
file mkdir $out
foreach v {sec_and_dom sec_add_dom sec_mux_dom a2b_dom cmp_geq_dom sec_abs_dom sec_abs_dom_v2
           b2a_dom b2a_bit_dom masked_expand masked_expand_v2 fht_engine fht_stream
           masked_findpeaks masked_findpeaks_v2 masked_rm_decoder masked_rm_decoder_v2
           rm_decoder rm_decoder_folded rm_decoder_bram rm_decoder_stream} {
    read_verilog [list "$rtl/$v.v"]
}
read_verilog [list "$here/ooc_wrap.v"]
synth_design -top ooc_wrap -part $part -mode out_of_context -verilog_define $def=1
create_clock -name clk -period $period [get_ports clk]
opt_design
place_design
phys_opt_design
route_design
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set fmax [expr {1000.0 / ($period - $wns)}]
report_timing_summary -file "$out/timing_summary.rpt"
report_timing -max_paths 5 -file "$out/critical_paths.rpt"
report_utilization -hierarchical -file "$out/util_hier.rpt"
report_utilization -file "$out/util.rpt"
set fh [open "$out/result.txt" w]
puts $fh "variant=$def period_ns=$period wns_ns=$wns fmax_mhz=[format %.1f $fmax]"
close $fh
puts "OOC_RESULT variant=$def period_ns=$period wns_ns=$wns fmax_mhz=[format %.1f $fmax]"
