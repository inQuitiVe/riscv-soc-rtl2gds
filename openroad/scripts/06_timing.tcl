# Licensed under the Apache License, Version 2.0, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0
#
# Stage 06: timing of the finished layout with the resistance and capacitance of its real wires.
# It runs after the outputs are written, because extract_parasitics removes metal patches from the
# open database. Nothing is saved from here except the SPEF file and the report.

source scripts/startup.tcl
load_checkpoint 04_${proj_name}.routed

set rcx_rules "${pdk_dir}/ihp-sg13g2/libs.tech/librelane/IHP_rcx_patterns.rules"
if {![file exists $rcx_rules]} {utl::error ORD 9001 "No extraction rules at $rcx_rules"}

define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file $rcx_rules
write_spef ${out_dir}/${proj_name}.spef
foreach corner {tt ff} {read_spef -corner $corner ${out_dir}/${proj_name}.spef}
report_metrics "06_${proj_name}.extracted"

utl::report "Setup:"
report_worst_slack -max
utl::report "Hold:"
report_worst_slack -min
