//bascially does everything, the FSM, the note sequence, the score, the drum picture, the hit ring, and the notes on screen


module drum_core (clk, resetn, song_sel, restart, x, y, color, write, note_x, y_Q, hit_inside, hit_rim, score, bgm_go, go_title);
    
    parameter TICK_PERIOD = 777350; //clock cycles per frame tick, tuned so 16 song entries = one measure at 120.602 BPM (about 64.3 ticks a second)

    input clk; //50MHz clock
    input resetn; //everything restarts 
    input [1:0] song_sel; //which song: 0 = level 6, 1 = level 3, 2 = level 10 (from the keys in drum_top)
    input restart; //pulse for one clock to start the chosen song again from the beginning
    input hit_inside; //pulse for one clock when an INSIDE key (g/h) is pressed
    input hit_rim; //pulse for one clock when a RIM key (f/j) is pressed
    output [11:0] score; //how many notes were hit (3 BCD digits, shown on HEX5-HEX3)
    input go_title; //pulse for one clock to go back to the title screen (the R key)
    output bgm_go; //goes high once the background music should start (the 11th note of the chart reaches the hit ring), low again when a song restarts

    output [7:0] x; //horizontal position of pixel being drawn
    output [6:0] y; //verticle positon of pixel being drawn
    output [8:0] color; //colour of the pixel
    output write; //paint this pixel now

    //FOR DEBUGGING
    output [7:0] note_x; // exported for the HEX debug displays, left edge of the note
    output [4:0] y_Q; //what FSM state are we in

    // COLOURS (refers to colour binary)
    parameter BG = 9'b000_000_000; //black (for background and erasing)
    parameter NOTE_C = 9'b111_111_000; //yellow (note)
    //colours are 9 bits now (3 each for R, G, B). NOTE_C is for the INSIDE notes and NOTE_RIM_C is for the RIM notes
    parameter NOTE_RIM_C = 9'b111_000_111; //magenta (note for the rim)
    parameter HIT_C = 9'b111_000_000; //red (hit zone bar)
    parameter DRUM_C = 9'b000_000_111; //blue (drum)
    parameter SKY_C = 9'b001_001_010; //the sky colour of the background picture (used to wipe the score box)

    // layout of entire screen (everything is centred on y = 60, panel is 160x120)
    parameter DRUM_X = 0, DRUM_Y = 28, DRUM_WIDTH = 64, DRUM_H = 64; // drum on the left (sprite)
    parameter HIT_X  = 64, HIT_Y = 44, HIT_WIDTH = 32, HIT_H = 32; // hit ring (sprite), same height as the lane
    parameter NOTE_Y = 54, NOTE_WIDTH = 12, NOTE_H = 12; //note (sprite)
    parameter NOTE_START = 148;  // note's left edge when it starts (160 - NOTE_W)
    parameter NOTE_END = DRUM_X + DRUM_WIDTH; // stop just before the drum
    parameter TRAVEL = NOTE_START - NOTE_END;
    parameter SCORE_X = 104, SCORE_Y = 12; //top left of the score (3 digits on screen, 14x16 each, 16 pixels apart)
    parameter SPEED = 1; // pixels per tick (60 pixels per second)
    parameter BGM_BEAT_A = 80, BGM_BEAT_B = 80, BGM_BEAT_C = 80; //song entry that the background music starts on (80 = the 11th note of the level 1 chart, same time kept for the other two levels)
    parameter BGM_LEAD = (NOTE_START - (HIT_X + (HIT_WIDTH - NOTE_WIDTH) / 2)) / SPEED; //frame ticks a note takes to get from where it appears to the middle of the hit ring
    parameter LIT_TICKS = 8; //how many frame ticks the drum stays lit after a key press (about 1/8 of a second)

    // NOTE SEQUENCE (the song)
    parameter NUM_SLOTS = 8; //how many notes can be on screen at once (max 8)
    parameter BEAT_FRAMES = 8; //frame ticks per song entry (one entry = one 16th note of the chart)
    parameter SEQ_AW = 9; //bits for the beat number, 9 = room for up to 512 beats (song.hex has one line per beat)
    parameter SEQ_LEN = 176; //how many entries the song has before it loops (the three charts are 11 measures x 16 = 176)
    parameter SONG_A = "song_level1.hex"; //song_sel 0 (KEY3)
    parameter SONG_B = "song_level2.hex"; //song_sel 1 (KEY2)
    parameter SONG_C = "song_level3.hex"; //song_sel 2 (KEY1)
    //a note is on screen for TRAVEL/SPEED ticks, so make sure TRAVEL/(SPEED*BEAT_FRAMES) is less than NUM_SLOTS or new notes will overwrite old ones

    parameter CLEAR_SCREEN = 0; //1 = paint the whole screen BG at the start, 0 = skip it (needed once there is a background picture or it gets wiped)

    
    // FSM

    parameter CLEAR_S = 5'd0,  //start fillings screen with black
              CLEAR_W = 5'd1,  //wait for screen to fill
              DRUM_S  = 5'd2,  //start drawing drum
              DRUM_W  = 5'd3,  //wait for drum to draw
              HIT_S   = 5'd4,  //start drawing hit box
              HIT_W   = 5'd5,  //wait for hit box to draw
              WAIT    = 5'd6,  //wait for next frames tick
              ERASE_S = 5'd7,  //start erasing note
              ERASE_W = 5'd8,  //wait for note to erase
              MOVE    = 5'd9,  //move the note one step
              NOTE_S  = 5'd10, //start drawing note
              NOTE_W  = 5'd11, //wait for note to draw
              SLOT    = 5'd12, //check if the slot we are on actually has a note in it
              NEXT    = 5'd13, //go to the next slot, or finish the frame if that was the last one
              CLEAN_S = 5'd14, //new song chosen: start wiping the note lane
              CLEAN_W = 5'd15, //wait for the lane to be wiped
              SC_E    = 5'd16, //score changed: start wiping the score box
              SC_EW   = 5'd17, //wait for the score box to be wiped
              SC_S    = 5'd18, //start drawing one score digit
              SC_W    = 5'd19, //wait for the digit to draw, then next digit (or finish)
              TTL_S   = 5'd20, //title screen: start drawing the START GAME picture
              TTL_W   = 5'd21; //wait for the START GAME picture to draw

    reg [4:0] y_Q;
    reg [4:0] Y_D;

    wire tick; //output of big_counter
    reg  restart_req; //a new song was asked for, waiting until the FSM is idle to wipe the lane
    wire flush = (y_Q == CLEAN_S); //high while the lane is being wiped, puts the slots and song position back to the start
    reg  title = 1'b1; //1 = the title screen is showing (no ring, no notes, no score), a level key starts the game, reset also comes back here
    reg  want_title = 1'b1; //the next restart is going to the title screen (R key) rather than starting a game
    wire rdone; //output of draw_rect FSM (if its done drawing)
    wire [6:0] note_dist; //output of reg_en (how far the note has traveled)
    wire [6:0] dist_next; //the next value for note_dist
    reg  rstart; //goes to draw_rect to start drawing
    reg  [7:0] rx0, rw;
    reg  [6:0] ry0, rh;
    reg  [8:0] rcolor;

    //NOTE SEQUENCE stuff (the song, and the notes that are on screen)
    wire [2:0] k; //which slot the FSM is working on this frame
    reg [6:0] slot_dist [0:NUM_SLOTS-1]; //how far each slot's note has travelled (7 bits each, all packed together)
    reg [1:0] slot_type [0:NUM_SLOTS-1]; //what kind of note is in each slot (2 bits each): 01 = inside, 10 = rim, 11 = both
    reg slot_valid [0:NUM_SLOTS-1]; //is there a note in each slot
    reg [1:0] slot_got [0:NUM_SLOTS-1]; //which parts of each note have been hit already (same coding as slot_type)
    reg slot_hit [0:NUM_SLOTS-1]; //this slot's note was fully hit, the FSM erases it next time it gets to the slot
    reg  [NUM_SLOTS-1:0] cand; //this slot's note is in the hit zone and the key that was just pressed matches it
    reg  [NUM_SLOTS-1:0] comp; //pressing this key finishes the note in this slot
    wire [1:0] note_type; //type of the note in slot k

    //sprite painters (drum + notes) and draw_rect's own pixel outputs
    reg  hstart;  //start drawing the hit ring
    wire [7:0] hx; wire [6:0] hy; wire [8:0] hcolor; wire hwrite, hdone;
    reg  sstart, nstart;  //start drawing the drum / note picture
    reg  [1:0] sframe;    //drum picture: 0 normal, 1 inside lit, 2 rim lit
    wire [1:0] nframe = (note_type == 2'b11) ? 2'd2 : (note_type == 2'b10) ? 2'd1 : 2'd0; //note picture: 0 inside, 1 rim, 2 both
    wire [7:0] sx, nx, px;  wire [6:0] sy, ny, py;
    wire [8:0] scolor, ncolor, pcolor;  wire swrite, nwrite, pwrite;
    wire sdone, ndone;

    //title picture (START GAME), drawn in the lane while the title screen is up
    reg  tstart; //start drawing the title picture
    wire [7:0] tx; wire [6:0] ty; wire [8:0] tcolor; wire twrite, tdone;

    //score picture (3 digits, drawn with the digit sprite)
    reg  gstart; //start drawing one score digit
    wire [7:0] gx; wire [6:0] gy; wire [8:0] gcolor; wire gwrite, gdone;
    reg  [11:0] drawn_score; //the score that is on the screen (FFF = nothing drawn yet)
    wire score_dirty = (drawn_score != score) && !title; //the score on the screen is out of date, redraw it
    wire [1:0] dig; //which digit is being drawn: 0 hundreds, 1 tens, 2 ones
    wire [3:0] dig_val = (dig == 2'd0) ? drawn_score[11:8] : (dig == 2'd1) ? drawn_score[7:4] : drawn_score[3:0]; //its number = the sprite frame
    wire [8:0] note_color; //colour that note gets drawn in
    wire arrived; //the note in slot k reaches the drum on its next step
    wire [5:0] beat_cnt; //counts frame ticks up to BEAT_FRAMES
    wire beat; //one pulse per beat
    wire [SEQ_AW-1:0] seq_idx; //which beat of the song we are on
    wire [1:0] seq_note; //what the song says for this beat: 00 rest, 01 inside, 10 rim
    wire spawn; //put a new note on the screen this frame
    wire [2:0] spawn_idx; //which slot the new note goes into

    //GAME stuff (what the player pressed, which drum picture is showing, the score)
    wire [1:0] key_type = {hit_rim, hit_inside}; //the key just pressed, same coding as the notes: 01 = inside, 10 = rim
    reg  [1:0] drum_frame; //which drum picture should be showing: 0 normal, 1 inside lit, 2 rim lit
    reg  [1:0] drawn_frame; //which drum picture is on the screen right now
    reg  [3:0] lit_cnt; //frame ticks since the last key press
    reg  [3:0] lit_cnt_rim; //same thing for the rim key, so each half of the drum times out on its own (frame 3 = both halves lit)
    wire drum_dirty = (drum_frame != drawn_frame); //the drum on the screen is out of date, redraw it
    reg  hit_any; //a key press just landed on a note
    reg  [2:0] hit_idx; //which slot that note is in
    reg  [6:0] best_d; //how far the best note found so far has travelled
    integer j;
    reg  [3:0] sc0, sc1, sc2; //score, ones / tens / hundreds
    wire score_inc = hit_any && comp[hit_idx]; //this key press finishes a note
    assign score = {sc2, sc1, sc0};

    // state table
    always @(*)
    begin: state_table
        case (y_Q)

            CLEAR_S: if (CLEAR_SCREEN) Y_D = CLEAR_W; else Y_D = DRUM_S; //skip the clear if CLEAR_SCREEN is 0
            CLEAR_W: if (rdone) Y_D = DRUM_S; else Y_D = CLEAR_W;
            DRUM_S:  Y_D = DRUM_W;
            DRUM_W:  if (sdone) Y_D = title ? TTL_S : score_dirty ? SC_E : HIT_S; else Y_D = DRUM_W; //score picture is out of date so redraw it too
            HIT_S:   Y_D = HIT_W;
            HIT_W:   if (hdone) Y_D = WAIT; else Y_D = HIT_W;
            WAIT:    if (restart_req) Y_D = CLEAN_S; else if (tick) Y_D = SLOT; else Y_D = WAIT; //a new frame starts at slot 0
            SLOT:    if (slot_valid[k]) Y_D = ERASE_S; else Y_D = NEXT; // empty slot, nothing to do
            ERASE_S: Y_D = ERASE_W;
            ERASE_W: if (rdone) Y_D = MOVE; else Y_D = ERASE_W;
            MOVE:    if (arrived) Y_D = NEXT; else Y_D = NOTE_S; //if it arrived it just stays erased
            NOTE_S:  Y_D = NOTE_W;

            // after the note is drawn, redraw the hit zone (the erase may have cut into it)
            NOTE_W:  if (ndone) Y_D = NEXT; else Y_D = NOTE_W;
            CLEAN_S: Y_D = CLEAN_W;
            CLEAN_W: if (rdone) Y_D = title ? SC_E : HIT_S; else Y_D = CLEAN_W; //then the ring gets redrawn and we go back to WAIT
            NEXT:    if (k == NUM_SLOTS - 1) Y_D = drum_dirty ? DRUM_S : score_dirty ? SC_E : title ? WAIT : HIT_S; else Y_D = SLOT; //last slot done so redraw the hit zone

            SC_E:    Y_D = SC_EW;
            SC_EW:   if (rdone) Y_D = title ? TTL_S : SC_S; else Y_D = SC_EW; //on the title screen the score box is only wiped, no digits
            SC_S:    Y_D = SC_W;
            SC_W:    if (gdone) Y_D = (dig == 2'd2) ? HIT_S : SC_S; else Y_D = SC_W; //after the last digit redraw the hit zone

            TTL_S:   Y_D = TTL_W;
            TTL_W:   if (tdone) Y_D = WAIT; else Y_D = TTL_W;

            default: Y_D = CLEAR_S;

        endcase
    end

    // state flip-flops 
    always @(posedge clk)
    begin: state_FFs
        if (!resetn)
            y_Q <= CLEAR_S;
        else
            y_Q <= Y_D;
    end

    // FSM outputs 
    always @(*)
    begin: fsm_outputs

        rstart = 1'b0;
        sstart = 1'b0; sframe = 2'd0; nstart = 1'b0; hstart = 1'b0; gstart = 1'b0; tstart = 1'b0; //gstart needs a default too or it gets stuck high and the digit keeps redrawing itself
        rx0 = 8'd0; 
        ry0 = 7'd0; 
        rw = 8'd1; 
        rh = 7'd1; 
        rcolor = BG;

        case (y_Q) // decides which thing to draw/erase using draw_rect depending on state
            CLEAR_S: begin rstart = CLEAR_SCREEN; rx0 = 0; ry0 = 0; rw = 160; rh = 120; rcolor = BG; end
            DRUM_S:  begin sstart = 1; sframe = drum_frame; end
            HIT_S:   begin hstart = 1; end
            CLEAN_S: begin rstart = 1; rx0 = 64; ry0 = 44; rw = 96; rh = 32; rcolor = BG; end //black over the whole lane (the ring is redrawn right after)
            ERASE_S: begin rstart = 1; rx0 = note_x; ry0 = NOTE_Y; rw = NOTE_WIDTH; rh = NOTE_H; rcolor = BG;     end
            NOTE_S:  begin nstart = 1; end
            SC_E:    begin rstart = 1; rx0 = SCORE_X - 2; ry0 = SCORE_Y - 2; rw = 50; rh = 20; rcolor = SKY_C; end //wipe the old score
            SC_S:    begin gstart = 1; end
            TTL_S:   begin tstart = 1; end
            default: ;
        endcase
    end

    // changing song: the keys pulse restart, we remember it until the FSM is waiting for a frame, then wipe the lane,
    // and flush (high in CLEAN_S) puts every slot, the beat counter and the song position back to the start
    always @(posedge clk)
        if (!resetn) restart_req <= 1'b0;
        else if (restart || go_title) restart_req <= 1'b1;
        else if (y_Q == CLEAN_S) restart_req <= 1'b0;

    //title screen: starts on it after reset, R asks for it again, a level key asks for the game, and it changes when the lane gets wiped (flush)
    always @(posedge clk)
        if (!resetn) begin title <= 1'b1; want_title <= 1'b1; end
        else begin
            if (go_title) want_title <= 1'b1;
            else if (restart) want_title <= 1'b0;
            if (flush) title <= want_title;
        end

    // DATAPATH 

    //the note the FSM is working on right now is the one in slot k, so pull out its distance, type and colour
    assign note_dist = slot_dist[k];
    assign note_type = slot_type[k];
    assign note_color = (note_type == 2'b10) ? NOTE_RIM_C : NOTE_C; //rim notes get their own colour

    // distance travelled - if on next step note touches drum then 0, else make another step
    assign dist_next = (note_dist + SPEED >= TRAVEL) ? 7'd0 : (note_dist + SPEED);

    //the note reaches the drum on its next step, it gets erased and the slot is freed up (before it just wrapped around)
    assign arrived = (note_dist + SPEED >= TRAVEL) || slot_hit[k]; //a note that was hit is erased and freed up the same way

    //if in move state then copy dist_next into note_dist otherwise save/hold its value
    //there is a copy of these registers for every slot (generate just makes the copies in a loop), only the slot k that the FSM is on gets moved
    //(the slots are arrays now, one entry per slot, and this one block updates them, so there is no generate loop any more)
    integer i;
    always @(posedge clk) begin: slots
        if (!resetn || flush) begin
            for (i = 0; i < NUM_SLOTS; i = i + 1) begin
                slot_dist[i] <= 7'd0; slot_type[i] <= 2'd0; slot_valid[i] <= 1'b0; slot_got[i] <= 2'd0; slot_hit[i] <= 1'b0;
            end
        end else begin
             //GAME: judging a hit on this slot
            if (hit_any) begin //the key press counts for this slot (hit_idx)
                slot_got[hit_idx][0] <= slot_got[hit_idx][0] || key_type[0];
                slot_got[hit_idx][1] <= slot_got[hit_idx][1] || key_type[1]; //parts hit so far
                if (comp[hit_idx]) slot_hit[hit_idx] <= 1'b1; //note fully hit
            end
            if (y_Q == MOVE) begin // this slot is the one being moved (slot k)
                slot_dist[k] <= dist_next;
                if (arrived) begin
                    slot_valid[k] <= 1'b0; //1 when spawned, 0 once it arrives
                    slot_got[k] <= 2'd0; slot_hit[k] <= 1'b0; //hit marks are wiped when the note is spawned/erased
                end
            end
            if (spawn) begin //the new note goes into this slot (spawn_idx)
                slot_dist[spawn_idx] <= 7'd0; //distance, cleared to 0 when a note spawns
                slot_type[spawn_idx] <= seq_note; //type, saved when a note spawns
                slot_valid[spawn_idx] <= 1'b1;
                slot_got[spawn_idx] <= 2'd0; slot_hit[spawn_idx] <= 1'b0; //hit marks are wiped when the note is spawned/erased
            end
        end
    end

    //GAME: judging a hit on this slot (done for every slot)
    //the note is in the hit zone when any part of it overlaps the hit box, and the key has to martch a part of it that is not hit yet
    reg [7:0] nx_i; //this note's left edge
    integer c;
    always @(*) begin
        for (c = 0; c < NUM_SLOTS; c = c + 1) begin
            nx_i = NOTE_START - slot_dist[c];
            cand[c] = slot_valid[c] && !slot_hit[c] && (nx_i < HIT_X + HIT_WIDTH) && (nx_i + NOTE_WIDTH > HIT_X)
                    && ((slot_type[c][0] && key_type[0] && !slot_got[c][0]) || (slot_type[c][1] && key_type[1] && !slot_got[c][1]));
            comp[c] = ((slot_got[c][0] || key_type[0]) == slot_type[c][0]) && ((slot_got[c][1] || key_type[1]) == slot_type[c][1]); //a BOTH note needs both keys
        end
    end

    // NOTE SEQUENCE

    //beat coutner - counts frame ticks, one beat pulse every BEAT_FRAMES ticks (and clears itself on the beat)
    assign beat = tick && (beat_cnt == BEAT_FRAMES - 1);
    count_n #(6) BEATC (tick, clk, resetn && !beat && !flush, beat_cnt);

    //song position - steps to the next beat of the song every beat, back to the start after the last one
    count_n #(SEQ_AW) SEQC (beat, clk, resetn && !(beat && (seq_idx == SEQ_LEN - 1)) && !flush, seq_idx);

    //the song itself, a small ROM (edit song.hex to change the song)
    note_seq #(SEQ_AW, 2**SEQ_AW, SONG_A, SONG_B, SONG_C) SEQ (song_sel, seq_idx, seq_note);

    //song end - after the last entry of the song no more notes get spawned (the ones already on screen finish their trip), a new song or reset clears it
    reg song_done;
    always @(posedge clk)
        if (!resetn || flush) song_done <= 1'b0;
        else if (beat && (seq_idx == SEQ_LEN - 1)) song_done <= 1'b1;

    //spawn a new note on a beat that has a note in it (only when the FSM is waiting so nothing is mid draw)
    assign spawn = (y_Q == WAIT) && beat && (seq_note != 2'b00) && !song_done && !title;

    //background music start - counts frame ticks since the song began,  the music starts when the chosen entry's note has reached the hit ring
    wire [10:0] play_ticks;
    wire [10:0] bgm_delay = (((song_sel == 2'd1) ? BGM_BEAT_B : (song_sel == 2'd2) ? BGM_BEAT_C : BGM_BEAT_A) + 1) * BEAT_FRAMES + BGM_LEAD;
    assign bgm_go = (play_ticks >= bgm_delay) && !title;
    count_n #(11) PLAYC (tick && !bgm_go && !title, clk, resetn && !flush, play_ticks);

    //which slot the next new note goes into, goes round and round the slots
    count_n #(3) SPAWNI (spawn, clk, resetn && !(spawn && (spawn_idx == NUM_SLOTS - 1)) && !flush, spawn_idx);

    //slot counter - which slot the FSM is on, goes up on NEXT and is held at 0 while waiting for the next frame
    count_n #(3) SLOTC (y_Q == NEXT, clk, resetn && !(y_Q == WAIT), k);

    // GAME
    //the key lights up its part of the drum: inside key -> frame 1, rim key -> frame 2, and it goes back to normal after LIT_TICKS frames
    //drawn_frame remembers what was last drawn so the FSM redraws the drum (at the end of a frame) only when it changed
    always @(posedge clk)
        if (!resetn) begin
            drum_frame <= 2'd0; drawn_frame <= 2'd0; lit_cnt <= 4'd0; lit_cnt_rim <= 4'd0;
        end else begin
            if (hit_inside)     begin drum_frame[0] <= 1'b1; lit_cnt <= 4'd0; end
            else if (tick) begin
                if (lit_cnt == LIT_TICKS - 1) drum_frame[0] <= 1'b0;
                else lit_cnt <= lit_cnt + 1'b1;
            end
            if (hit_rim)        begin drum_frame[1] <= 1'b1; lit_cnt_rim <= 4'd0; end
            else if (tick) begin
                if (lit_cnt_rim == LIT_TICKS - 1) drum_frame[1] <= 1'b0;
                else lit_cnt_rim <= lit_cnt_rim + 1'b1;
            end
            if (y_Q == DRUM_S) drawn_frame <= drum_frame;
        end

    //which note does the key press hit? of all the slots that match (cand) take the one that has travelled the furthest (the oldest)
    always @(*) begin
        hit_any = 1'b0; hit_idx = 3'd0; best_d = 7'd0;
        for (j = 0; j < NUM_SLOTS; j = j + 1)
            if (cand[j] && (!hit_any || slot_dist[j] > best_d)) begin
                hit_any = 1'b1; hit_idx = j[2:0]; best_d = slot_dist[j];
            end
    end

    //score counts up in BCD (so the HEX displays can show it straight away), stops at 999, and starts over with a new song
    always @(posedge clk)
        if (!resetn || flush) begin sc0 <= 4'd0; sc1 <= 4'd0; sc2 <= 4'd0; end
        else if (score_inc && score != 12'h999) begin
            if (sc0 == 4'd9) begin
                sc0 <= 4'd0;
                if (sc1 == 4'd9) begin sc1 <= 4'd0; sc2 <= sc2 + 1'b1; end
                else sc1 <= sc1 + 1'b1;
            end else sc0 <= sc0 + 1'b1;
        end

    // the note's left edge, starts at the right edge and moves left as the distance grows (turns distance into pizel postion)
    assign note_x = NOTE_START - note_dist;

    //makes the 60 Hz tick pulse that WAIT uses
    //#(TICK_PERIOD) sets how many clock cycles go by between ticks.
    big_counter #(TICK_PERIOD) FRAME (clk, resetn, tick);

    //score: remebre what is  being drawn, and count which digit we are on (back to 0 each time the score is redrawn)
    always @(posedge clk)
        if (!resetn) drawn_score <= 12'hFFF;
        else if (y_Q == SC_E) drawn_score <= score;
        else if (flush) drawn_score <= 12'hFFF; //a new song starts at 0 so the score always gets drawn again
    count_n #(2) DIGC (y_Q == SC_W && gdone, clk, resetn && !(y_Q == SC_E), dig);

    //the painter!!! takes the outputs of the FSM paints using draw_rect
    draw_rect R (clk, resetn, rstart, rx0, ry0, rw, rh, rcolor,
                 px, py, pcolor, pwrite, rdone);

    //drum picture (3 frames)
    draw_sprite #(.W(64), .H(64), .FW(2), .AW(14), .DEPTH(16384), .FILE("sprites/drum.hex"))
        DS (clk, resetn, sstart, DRUM_X, DRUM_Y, sframe, sx, sy, scolor, swrite, sdone);

    //note picture (2 frames)
    draw_sprite #(.W(12), .H(12), .FW(2), .AW(9), .DEPTH(432), .FILE("sprites/notes.hex"))
        NS (clk, resetn, nstart, note_x, NOTE_Y, nframe, nx, ny, ncolor, nwrite, ndone);

    // hit ring picture (1 frame)
    draw_sprite #(.W(32), .H(32), .FW(1), .AW(10), .DEPTH(1024), .FILE("sprites/hit.hex"))
        HS (clk, resetn, hstart, HIT_X, HIT_Y, 1'b0, hx, hy, hcolor, hwrite, hdone);

    //title picture (1 frame, START GAME)
    draw_sprite #(.W(92), .H(18), .FW(1), .AW(11), .DEPTH(1656), .FILE("sprites/title.hex"))
        TS (clk, resetn, tstart, 8'd66, 7'd51, 1'b0, tx, ty, tcolor, twrite, tdone);

    //digit picture (10 frames, 0-9)
    draw_sprite #(.W(14), .H(16), .FW(4), .AW(12), .DEPTH(2240), .FILE("sprites/digits.hex"))
        GS (clk, resetn, gstart, SCORE_X + {dig, 4'b0000}, SCORE_Y, dig_val, gx, gy, gcolor, gwrite, gdone);

    //only one painter is active at a time, so pick its pixels based on the state
    wire use_drum = (y_Q == DRUM_S) || (y_Q == DRUM_W);
    wire use_note = (y_Q == NOTE_S) || (y_Q == NOTE_W);
    wire use_hit  = (y_Q == HIT_S)  || (y_Q == HIT_W);
    wire use_score = (y_Q == SC_S)  || (y_Q == SC_W);
    wire use_title = (y_Q == TTL_S) || (y_Q == TTL_W);
    assign x = use_drum ? sx : use_note ? nx : use_hit ? hx : use_score ? gx : use_title ? tx : px;
    assign y = use_drum ? sy : use_note ? ny : use_hit ? hy : use_score ? gy : use_title ? ty : py;
    assign color = use_drum ? scolor : use_note ? ncolor : use_hit ? hcolor : use_score ? gcolor : use_title ? tcolor : pcolor;
    assign write = use_drum ? swrite : use_note ? nwrite : use_hit ? hwrite : use_score ? gwrite : use_title ? twrite : pwrite;

endmodule