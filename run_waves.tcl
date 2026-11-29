# ModelSim: File > Change Directory to the PROJECT folder (same as before), put tb_waves.v there too, then:  do run_waves.tcl
quit -sim
vlib work
vlog reg_en.v count_n.v big_counter.v note_seq.v draw_rect.v sprites/sprite_rom.v sprites/draw_sprite.v drum_core.v tb_waves.v
vsim -voptargs=+acc work.tb_waves

config wave -signalnamewidth 1
add wave -divider "CHECKS  (green should turn to 1, red should stay 0)"
add wave -label "ALL OK" -color Green -height 30 /tb_waves/all_ok
add wave -label "drum+ring painted OK"          -color Green /tb_waves/ok_init_paint
add wave -label "first note appeared"           -color Green /tb_waves/ok_first_note
add wave -label "note reached drum + removed"   -color Green /tb_waves/ok_note_arrived
add wave -label "old notes wiped on song switch" -color Green /tb_waves/ok_switch_cleared
add wave -label "new song made a note"          -color Green /tb_waves/ok_new_song_note
add wave -label "ERROR: pixel off screen"       -color Red /tb_waves/err_off_screen
add wave -label "ERROR: slot overwritten"       -color Red /tb_waves/err_overwrite
add wave -label "ERROR: frame tick missed"      -color Red /tb_waves/err_missed_tick
add wave -divider "SONG"
add wave -label "song playing"            -radix ascii -color Yellow /tb_waves/song_name
add wave -label "KEY pressed (restart)"   /tb_waves/restart
add wave -label "beat number"             -radix unsigned /tb_waves/dut/seq_idx
add wave -label "this beat's note"        -radix ascii /tb_waves/note_name
add wave -label "note spawned"            /tb_waves/dut/spawn
add wave -divider "NOTES ON SCREEN"
add wave -label "how many notes" -radix unsigned -format Analog-Step -height 50 -min 0 -max 8 /tb_waves/notes_on_screen
add wave -label "slots in use"   -radix binary /tb_waves/dut/slot_valid
add wave -divider "WHAT THE DRAWING LOGIC IS DOING"
add wave -label "state" -radix ascii -color Cyan /tb_waves/state_name
add wave -label "pixel written" /tb_waves/write
add wave -label "pixel x" -radix unsigned /tb_waves/x
add wave -label "pixel y" -radix unsigned /tb_waves/y
add wave -label "clock" /tb_waves/clk

run -all
wave zoom full
