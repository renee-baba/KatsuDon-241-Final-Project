// board top level

module drum_top (CLOCK_50, KEY, SW, PS2_CLK, PS2_DAT, AUD_ADCDAT, AUD_BCLK, AUD_ADCLRCK, AUD_DACLRCK, FPGA_I2C_SDAT, AUD_XCK, AUD_DACDAT, FPGA_I2C_SCLK, HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, VGA_R, VGA_G, VGA_B, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK);
   
    input CLOCK_50;
    input  [3:0] KEY; //KEY0 = active low reset, KEY3 = level 1, KEY2 = level 2, KEY1 = level 3
    output [6:0] HEX0, HEX1, HEX2;
    output [6:0] HEX3, HEX4, HEX5; //score (HEX5 = hundreds, HEX4 = tens, HEX3 = ones)

    //audio side (sound effects + background music + PS2 keyboard hits), all inside audio_demo
    input [3:0] SW; //SW0 = background music on/off
    input PS2_CLK, PS2_DAT; //keyboard: g/h = don, f/j = ka
    input AUD_ADCDAT;
    inout AUD_BCLK, AUD_ADCLRCK, AUD_DACLRCK;
    inout FPGA_I2C_SDAT;
    output AUD_XCK, AUD_DACDAT;
    output FPGA_I2C_SCLK;

    //monitor adapter stuffs
    output [7:0] VGA_R, VGA_G, VGA_B; //colour
    output VGA_HS, VGA_VS; //horizontal and verticle position on monitor
    output VGA_BLANK_N, VGA_SYNC_N, VGA_CLK;

    wire [7:0] x; //x pixel position
    wire [6:0] y; //y pixel position
    wire [8:0] color; //RGB
    wire write; //paint this pixel

    //debugging on HEX displays
    wire [7:0] note_x; //notes x position
    wire [4:0] state; //FSM state

    //game side: which part of the drum the keyboard just hit, and the score
    wire hit_inside, hit_rim; //one clock pulse per key press (g/h = inside, f/j = rim)
    wire [11:0] score; //3 BCD digits
    wire bgm_go; //high when the background music is allowed to start
    wire go_title; //pulse from the R key, back to the title screen

    //instantiae the drum_core, this gives a stream of pixel writes for the adapter to monitor to use 
    //song choice: the keys are active low, so flip them, line them up with the clock (3 flip-flops), and a new press is the moment the
    //flipped key goes from 0 to 1. KEY3 = level 1, KEY2 = level 2, KEY1 = level 3, and the song restarts from the beginning each time.
    reg [2:0] pr1, pr2, pr3;
    reg [1:0] song_sel;
    wire key_lvl1, key_lvl2, key_lvl3;
    wire [2:0] press;
    assign press[2] = pr2[2] && ~pr3[2];   // KEY3
    assign press[1] = pr2[1] && ~pr3[1];   // KEY2
    assign press[0] = pr2[0] && ~pr3[0];   // KEY1

    wire [2:0] sel_trig;
    assign sel_trig[2] = press[2] || key_lvl3;
    assign sel_trig[1] = press[1] || key_lvl2;
    assign sel_trig[0] = press[0] || key_lvl1;

    wire restart = sel_trig[2] || sel_trig[1] || sel_trig[0];

    always @(posedge CLOCK_50)
    begin
        pr1 <= ~KEY[3:1];
        pr2 <= pr1;
        pr3 <= pr2;
        if (~KEY[0]) song_sel <= 2'd0; //reset goes back to level 1
        else if (sel_trig[2]) song_sel <= 2'd0;
        else if (sel_trig[1]) song_sel <= 2'd1;
        else if (sel_trig[0]) song_sel <= 2'd2;
    end


    drum_core CORE (CLOCK_50, KEY[0], song_sel, restart, x, y, color, write, note_x, state, hit_inside, hit_rim, score, bgm_go, go_title);

    //audio, KEY1 and KEY2 are used for song select on this board so audio_demo sees them as never pressed (tied high),
    //the don/ka sounds come from the PS2 keyboard instead. KEY0 is still the shared active low reset.
    audio_demo AUDIO (
        .CLOCK_50(CLOCK_50), .KEY({KEY[3], 1'b1, 1'b1, KEY[0]}), .PS2_CLK(PS2_CLK), .PS2_DAT(PS2_DAT),
        .AUD_ADCDAT(AUD_ADCDAT), .AUD_BCLK(AUD_BCLK), .AUD_ADCLRCK(AUD_ADCLRCK), .AUD_DACLRCK(AUD_DACLRCK),
        .FPGA_I2C_SDAT(FPGA_I2C_SDAT), .AUD_XCK(AUD_XCK), .AUD_DACDAT(AUD_DACDAT), .FPGA_I2C_SCLK(FPGA_I2C_SCLK), .SW(SW),
        .hit_inside(hit_inside), .hit_rim(hit_rim), .key_lvl1(key_lvl1), .key_lvl2(key_lvl2), .key_lvl3(key_lvl3), .bgm_go(bgm_go), .key_title(go_title));

    vga_adapter VGA (

        //connecting the adpater ports
        .resetn(KEY[0]), .clock(CLOCK_50),
        .color(color), .x(x), .y(y), .write(write),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK));

    defparam VGA.RESOLUTION = "160x120"; //screen size (why x is 8bits ad y is 7bits)
    defparam VGA.COLOR_DEPTH = 9; //three bits per pixel for each RBG colour
    defparam VGA.BACKGROUND_IMAGE = "./MIF/background_160_9.mif"; //background picture (black note lane)

    //degubbing with the hex displays use the hex_decoder
    hex7seg h0 (note_x[3:0], HEX0);
    hex7seg h1 (note_x[7:4], HEX1);
    hex7seg h2 (state[3:0], HEX2);

    //score on the other three HEX displays
    hex7seg h3 (score[3:0], HEX3);
    hex7seg h4 (score[7:4], HEX4);
    hex7seg h5 (score[11:8], HEX5);
endmodule
