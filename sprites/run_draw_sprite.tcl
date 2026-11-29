# In ModelSim: File > Change Directory to the folder holding this script, test_sprite.hex and
# the .v files (copy reg_en.v and count_n.v here too), then:  do run_draw_sprite.tcl
quit -sim
vlib work
vlog reg_en.v count_n.v sprite_rom.v draw_sprite.v tb_draw_sprite.v
vsim -voptargs=+acc work.tb_draw_sprite
add wave *
add wave sim:/tb_draw_sprite/dut/y_Q
add wave sim:/tb_draw_sprite/dut/addr
add wave sim:/tb_draw_sprite/dut/rom_q
run -all
