`timescale 1ns/1ps
// Draws frame 1 of a 4x4, 2-frame test sprite at (10,20) and checks that the number of
// plotted pixels equals the number of opaque pixels in that frame (read straight from the hex file).
// Run it from the folder that contains test_sprite.hex.
module tb_draw_sprite;
    reg clk = 0, resetn = 0, start = 0;
    reg [7:0] x0 = 10;
    reg [6:0] y0 = 20;
    reg frame = 1;
    wire [7:0] x;
    wire [6:0] y;
    wire [8:0] color_out;
    wire plot, done;
    integer plots = 0, expected = 0, i;
    reg [9:0] m [0:31];

    draw_sprite #(.W(4), .H(4), .FW(1), .AW(5), .DEPTH(32), .FILE("test_sprite.hex"))
        dut (clk, resetn, start, x0, y0, frame, x, y, color_out, plot, done);

    always #5 clk = ~clk;

    always @(posedge clk) if (plot) begin
        plots = plots + 1;
        $display("t=%0t plot (%0d,%0d) color=%h", $time, x, y, color_out);
    end

    initial begin
        $dumpfile("tb_draw_sprite.vcd"); $dumpvars(0, tb_draw_sprite);
        $readmemh("test_sprite.hex", m);
        for (i = 16; i < 32; i = i + 1)           // frame 1 = words 16..31
            if ((m[i] >> 9) & 1) expected = expected + 1;
        #22 resetn = 1;
        #20 start = 1; #10 start = 0;
        wait (done); #20;
        $display("pixels plotted = %0d (expect %0d)", plots, expected);
        if (plots == expected) $display("PASS"); else $display("FAIL");
        $finish;
    end
endmodule
