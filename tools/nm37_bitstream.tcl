# vivado -mode batch -source tools/nm37_bitstream.tcl -tclargs route.dcp NEW_DIR timed|untimed
# Use "resume" as a fourth argument only after nm37_postroute.tcl has finished.
if {$argc ni {3 4}} {error "expected checkpoint, new output directory, timed|untimed and optional resume"}
set script [file join [file dirname [file normalize [info script]]] nm37_postroute.tcl]
set input [file normalize [lindex $argv 0]]
set output [file normalize [lindex $argv 1]]
set kind [lindex $argv 2]
set expected [dict get {timed xcvu37p-fsvh2892-2L-e untimed xcvu37p_civ-fsvh2892-2L-e} $kind]
if {$argc == 4} {
    if {[lindex $argv 3] ne "resume" || [file tail $input] ne "candidate.dcp"} {
        error "resume requires candidate.dcp"
    }
    if {[file exists $output]} {error "output exists"}
    file mkdir $output
    cd $output
    set_param general.maxThreads 8
    open_checkpoint $input
} else {
    set argv [list $input $output]
    set argc 2
    source $script
}
set actual [get_property PART [current_design]]
if {![string equal -nocase $expected $actual]} {
    error "unexpected part $actual for $kind (expected $expected)"
}
set fd [open part.txt w]
puts $fd "$kind $actual"
close $fd
report_route_status -file route.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file timing.rpt
report_utilization -file utilization.rpt
puts "NM37 BITGEN $kind $actual"
flush stdout
write_bitstream system.bit
if {$kind eq "timed"} {
    write_debug_probes system.ltx
} else {
    write_debug_probes debug_nets.ltx
}
puts "NM37 BITGEN FINISHED $kind"
