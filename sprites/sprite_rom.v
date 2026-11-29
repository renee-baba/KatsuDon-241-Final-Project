// sprite_rom: read-only memory filled from a .hex file ($readmemh). One 10-bit word per pixel:
// bit 9 = opaque, bits 8..0 = colour {R,G,B}. Data appears ONE clock cycle after the address.
module sprite_rom (clk, addr, q);
    parameter WIDTH = 10;
    parameter AW    = 10;              // address bits
    parameter DEPTH = 1024;            // number of words
    parameter FILE  = "sprite.hex";

    input clk;
    input  [AW-1:0] addr;
    output reg [WIDTH-1:0] q;

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    initial $readmemh(FILE, mem);

    always @(posedge clk)
        q <= mem[addr];
endmodule
