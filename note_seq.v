// the song! one entry for every beat, read from the song files (one line per beat, loops back to the start)
// each line of a song file is one digit:  0 = rest (no note), 1 = INSIDE note, 2 = RIM note, 3 = BOTH
// three songs are loaded and sel picks which one is playing (the keys in drum_top choose it)

module note_seq (sel, idx, note);

    parameter AW    = 9;               // bits in the beat number
    parameter DEPTH = 512;             // number of beats each file can hold
    parameter FILE0 = "song_level1.hex";
    parameter FILE1 = "song_level2.hex";
    parameter FILE2 = "song_level3.hex";

    input  [1:0] sel;                  // which song
    input  [AW-1:0] idx;               // which beat of the song
    output [1:0] note;                 // what happens on that beat

    reg [1:0] mem0 [0:DEPTH-1];
    reg [1:0] mem1 [0:DEPTH-1];
    reg [1:0] mem2 [0:DEPTH-1];
    initial begin
        $readmemh(FILE0, mem0);
        $readmemh(FILE1, mem1);
        $readmemh(FILE2, mem2);
    end

    assign note = (sel == 2'd1) ? mem1[idx] :
                  (sel == 2'd2) ? mem2[idx] : mem0[idx];

endmodule
