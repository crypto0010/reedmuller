# Share-domain floorplan for the rev.-2 masked decoder (addresses SRL/LUTRAM coupling).
# The two share-wise FHT engines hold the only large share-wise memories (SRLC32E
# delay lines). They are confined to different clock regions so that no SLICEM
# (and hence no shared LUT6 / SRL site, carry chain or local routing) ever holds
# both shares of one FHT coefficient.
create_pblock pb_share0
add_cells_to_pblock [get_pblocks pb_share0] [get_cells u_mdec/u_fht0]
resize_pblock [get_pblocks pb_share0] -add {CLOCKREGION_X0Y1:CLOCKREGION_X0Y1}
set_property CONTAIN_ROUTING 1 [get_pblocks pb_share0]

create_pblock pb_share1
add_cells_to_pblock [get_pblocks pb_share1] [get_cells u_mdec/u_fht1]
resize_pblock [get_pblocks pb_share1] -add {CLOCKREGION_X1Y1:CLOCKREGION_X1Y1}
set_property CONTAIN_ROUTING 1 [get_pblocks pb_share1]
