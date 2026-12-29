# open shell checkpoint
open_checkpoint ${dcp_dir}/../../shell_${board}_${board}/dcp/synth.dcp

# read floorplan constraint
read_xdc ${dcp_dir}/../../../../shell/${board}/fpga/constraints/floorplan.xdc

# open role checkpoint
read_checkpoint -cell [get_cells xiangshan_i/u_role/inst] \
    ${dcp_dir}/synth.dcp

# CQ/CC diagnostic build: require insertion, never silently omit the ILA.
# Resolve from this file so the local and compilation-server copies both work.
set cqcc_script [file normalize [file join [file dirname [info script]] ../../../../tools/xdma_cq_cc_ila.tcl]]
puts "CQCC: loading $cqcc_script"
if {![file readable $cqcc_script]} {
    error "CQCC: script missing or unreadable: $cqcc_script"
}
source $cqcc_script
puts "CQCC: insertion completed"

# Design optimization
opt_design

# Save debug probe file
write_debug_probes -force ${out_dir}/debug_nets.ltx
