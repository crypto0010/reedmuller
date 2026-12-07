# Program the board and read the self-test counters twice, <gap> seconds apart.
# vivado -mode batch -source program_readout.tcl -tclargs <gap_seconds> [proj|proj_fp]
set gap [expr {[llength $argv] ? [lindex $argv 0] : 60}]
set bdir [file normalize [file dirname [info script]]]
set pdir [expr {[llength $argv] > 1 ? [lindex $argv 1] : "proj"}]
set impl "$bdir/$pdir/mdv2.runs/impl_1"
set bit [lindex [glob -nocomplain "$impl/*.bit"] 0]
set ltx [lindex [glob -nocomplain "$impl/*.ltx"] 0]
open_hw_manager; connect_hw_server; open_hw_target
set dev [lindex [get_hw_devices xc7a100t*] 0]; current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE $bit $dev
set_property PROBES.FILE $ltx $dev
program_hw_devices $dev
refresh_hw_device $dev
set vio [lindex [get_hw_vios -of_objects $dev] 0]
proc dump {vio tag} {
  refresh_hw_vio $vio
  foreach p [lsort [get_hw_probes -of_objects $vio]] {
    puts "READ $tag [clock format [clock seconds] -format %H:%M:%S] [get_property NAME $p] = [get_property INPUT_VALUE $p]"
  }
}
after 2000
dump $vio T0
after [expr {$gap * 1000}]
dump $vio T1
close_hw_target; disconnect_hw_server; close_hw_manager

