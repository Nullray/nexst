# Vivado -mode batch -source tools/nm37_postroute.tcl -tclargs route.dcp NEW_DIR
# Independent trial. No original checkpoint, bitstream or constraints are changed.
if {$argc != 2} {error "expected routed checkpoint and a new output directory"}
if {![info exists nm37_design_open]} {
    set src [file normalize [lindex $argv 0]]
    set out [file normalize [lindex $argv 1]]
    if {![file isfile $src] || [file exists $out]} {error "missing input or output exists"}
    file mkdir $out
    cd $out
    set_param general.maxThreads 8
    open_checkpoint $src
}
proc metrics {name} {
    report_timing_summary -delay_type min_max -report_unconstrained -file $name.rpt
    report_route_status -file $name.route
    report_high_fanout_nets -max_nets 50 -timing -file $name.fanout
}
metrics before
set paths [get_timing_paths -quiet -max_paths 5000 -nworst 1 -delay_type max -slack_lesser_than 0]
set count 0
foreach p $paths {
    if {[string match */user_reset_reg/C [get_property STARTPOINT_PIN $p]]} {incr count}
}
puts "NM37 reset setup endpoints in sample: $count"
if {$count > 0} {
    phys_opt_design -directive AggressiveFanoutOpt
}
if {[llength [get_timing_paths -quiet -delay_type max -slack_lesser_than 0]]} {
    phys_opt_design -directive AggressiveExplore
}
if {[llength [get_nets -quiet -hier -filter {ROUTE_STATUS == PARTIAL || ROUTE_STATUS == UNROUTED}]]} {
    route_design -eco
}
metrics after
report_drc -file after.drc
report_cdc -file after.cdc
write_checkpoint candidate.dcp
puts "NM37 candidate only. Review setup, hold, routing, DRC and CDC before use."
