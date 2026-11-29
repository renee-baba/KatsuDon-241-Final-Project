
// Same as reg_16_bit from Lab 4 part 2
// this is basically used to move the block accross the screen by either incementing OR wrapping back around to zero(reset)
// added a parametre to decide whether this is being used for x(8 bits) or y(7 bits) and create the appropiate number of registers

module count_n (enable, clk, clear, Q);
    parameter N = 8; //defualt is 8 bits
    input enable, clk, clear;
    output reg [N-1:0] Q;

    always @(posedge clk)
        begin
            if (!clear) //wrap back around
                Q <= 0;
            else if (enable) //move
                Q <= Q + 1;
        end
endmodule
