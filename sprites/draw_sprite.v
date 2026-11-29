// draw_sprite: like draw_rect, but each pixel's colour comes from a sprite ROM, and
// transparent pixels are skipped. Pulse start for 1 cycle while idle; done pulses at the end.
//
// ROM layout (made by img2mif.py): address = frame*W*H + y*W + x, word = {opaque, R[2:0], G[2:0], B[2:0]}.
// The ROM answers one clock late, so x, y and a "valid" flag are delayed one cycle to match it,
// and the FSM has an extra FLUSH state so the last pixel gets written before done.
module draw_sprite (clk, resetn, start, x0, y0, frame, x, y, color_out, plot, done);
    parameter W = 16, H = 16;          // sprite size in pixels
    parameter FW = 2;                  // bits in the frame number
    parameter AW = 10;                 // ROM address bits (enough for frames*W*H)
    parameter DEPTH = 1024;            // ROM words
    parameter FILE = "sprite.hex";

    input clk, resetn, start;
    input  [7:0] x0;
    input  [6:0] y0;
    input  [FW-1:0] frame;
    output [7:0] x;
    output [6:0] y;
    output [8:0] color_out;
    output plot, done;

    // ---------------- FSM ----------------
    parameter IDLE = 2'b00, DRAW = 2'b01, FLUSH = 2'b10, DONE = 2'b11;
    reg [1:0] y_Q, Y_D;

    wire [7:0] lx0, cx;
    wire [6:0] ly0, cy;
    wire [FW-1:0] lframe;

    wire end_row  = (cx == W - 1);
    wire end_rect = (cy == H - 1);

    always @(*)
    begin: state_table
        case (y_Q)
            IDLE:  if (start) Y_D = DRAW; else Y_D = IDLE;
            DRAW:  if (end_row & end_rect) Y_D = FLUSH; else Y_D = DRAW;
            FLUSH: Y_D = DONE;
            DONE:  Y_D = IDLE;
            default: Y_D = IDLE;
        endcase
    end

    always @(posedge clk)
    begin: state_FFs
        if (!resetn) y_Q <= IDLE;
        else         y_Q <= Y_D;
    end

    wire load = (y_Q == IDLE);         // keep capturing the request while idle
    wire run  = (y_Q == DRAW);
    assign done = (y_Q == DONE);

    // ---------------- datapath ----------------
    reg_en #(8)  RX0 (load, clk, resetn, x0,    lx0);
    reg_en #(7)  RY0 (load, clk, resetn, y0,    ly0);
    reg_en #(FW) RF  (load, clk, resetn, frame, lframe);

    count_n #(8) CX (run, clk, resetn & ~(y_Q == IDLE) & ~(run & end_row), cx);
    count_n #(7) CY (run & end_row, clk, resetn & ~(y_Q == IDLE) & ~(run & end_row & end_rect), cy);

    // ROM address for the pixel being requested this cycle
    wire [AW-1:0] addr = lframe * (W * H) + cy * W + cx;
    wire [9:0] rom_q;
    sprite_rom #(10, AW, DEPTH, FILE) ROM (clk, addr, rom_q);

    // delay the pixel position and "valid" by one cycle to line up with the ROM's answer
    reg [7:0] x_d;
    reg [6:0] y_d;
    reg valid_d;
    always @(posedge clk)
    begin
        if (!resetn) begin x_d <= 0; y_d <= 0; valid_d <= 0; end
        else begin
            x_d <= lx0 + cx;
            y_d <= ly0 + cy;
            valid_d <= run;
        end
    end

    assign x = x_d;
    assign y = y_d;
    assign color_out = rom_q[8:0];
    assign plot = valid_d & rom_q[9];  // only write opaque pixels
endmodule
