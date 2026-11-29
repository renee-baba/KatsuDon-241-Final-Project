# ModelSim: File > Change Directory to the PROJECT folder (the one that contains drum_core.v and the sprites folder), then:  do run_drum_core.tcl
# (put tb_drum_core.v in that same folder)
quit -sim
vlib work
vlog reg_en.v count_n.v big_counter.v note_seq.v draw_rect.v sprites/sprite_rom.v sprites/draw_sprite.v drum_core.v tb_drum_core.v
vsim -voptargs=+acc work.tb_drum_core
add wave sim:/tb_drum_core/dut/y_Q
add wave sim:/tb_drum_core/dut/seq_idx
add wave sim:/tb_drum_core/dut/slot_valid
add wave sim:/tb_drum_core/write
run -all
