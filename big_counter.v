// Big counter from Lab 4 part 3, basically creates the clock for the moving animation
// added period as a parameter to adjust speed of animation
// tick = 1 for one clock cycle every PERIOD cycles.

module big_counter (clk, resetn, tick);

    // 50MHx / 833333 = 60Hz, nice number to work with so 60 pixels per second
    parameter PERIOD = 833333; 

    input clk, resetn;
    output tick;
    reg [25:0] count;

    assign tick = (count == PERIOD - 1);

    always @(posedge clk)
        begin
            if (!resetn)
                count <= 0;
            else if (tick)
                count <= 0;
            else
                count <= count + 1;
        end
endmodule
