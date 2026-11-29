// N-bit register with enable and active-low synchronous clear.
// Same idea as the register in Lab 3 part 5, plus an enable (and a sync clear like the FSM labs).
module reg_en (enable, clk, clear, D, Q);
    parameter N = 8;
    input enable, clk, clear;
    input  [N-1:0] D;
    output reg [N-1:0] Q;

    always @(posedge clk)
        begin
            if (!clear)
                Q <= 0;
            else if (enable)
                Q <= D;
        end
endmodule
