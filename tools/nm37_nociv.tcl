# Reopen the original Nanhu routed design on the production VU37P.
if {$argc != 2} {error "expected native route.dcp and new output directory"}
set script [file join [file dirname [file normalize [info script]]] nm37_postroute.tcl]
set part xcvu37p-fsvh2892-2L-e
set input [file normalize [lindex $argv 0]]
set output [file normalize [lindex $argv 1]]
if {[file exists $output]} {error "output exists"}
file mkdir $output
cd $output
set_param general.maxThreads 8
open_checkpoint -part $part $input
if {![string equal -nocase [get_property PART [current_design]] $part]} {error "unexpected part"}
proc check_route {report} {
    set fd [open $report r]
    set data [read $fd]
    close $fd
    foreach {label key} {{routable nets} total {fully routed nets} routed {nets with routing errors} errors} {
        if {![regexp [format {%s\.+\s*:\s*([0-9]+)\s*:} $label] $data -> $key]} {error "missing $label"}
    }
    if {!$total || $total != $routed || $errors != 0} {error "incomplete routing in $report"}
    return $total
}
report_route_status -file migrated.route
if {[check_route migrated.route] != 1372928} {error "unexpected native baseline net count"}
set nm37_design_open 1
source $script
check_route after.route
report_bus_skew -file skew.rpt
report_utilization -file utilization.rpt
write_bitstream system.bit
write_debug_probes debug_nets.ltx
puts "NM37 NON-CIV BITGEN FINISHED"
