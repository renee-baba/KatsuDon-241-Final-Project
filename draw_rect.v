// draws a filled rectangle, one pixel per clock cycle.



module draw_rect (clk, resetn, start, x0, y0, w, h, color, x, y, color_out, plot, done);

    input clk; //50MHz clock
    input resetn; //rectangle goes back to start
    input start; //begin drawing
    input  [7:0] x0; //posotion of left edge of rectangle
    input  [7:0] w; //rectangle width
    input  [6:0] y0; //position of top edge of rectangle
    input  [6:0] h; //rectangles height
    input  [8:0] color; //red, green, blue (RGB)

    //outputs to adapter
    //these all pertain to the pixel being drawn 
    output [7:0] x; //x position of pixel
    output [6:0] y; //y postion
    output [8:0] color_out; //colour of the pixel
    output plot; //is drawing pixel
    output done; //is high for one cycle when the pixel is down being drawn

    // FSM

    parameter IDLE = 2'b00, DRAW = 2'b01, DONE = 2'b10;
    reg [1:0] y_Q; //what state im in 
    reg [1:0] Y_D; //what state should i go to 

    //latched means SAVED, so the normal values eg x0 can change but we need a saved version lx0
    wire [7:0] lx0, lw, cx;    // latched x0, latched width, column counter
    wire [6:0] ly0, lh, cy;    // latched y0, latched height, row counter
    wire [8:0] lcolor;

    wire end_row  = (cx == lw - 1);   // last pixel of the current row
    wire end_rect = (cy == lh - 1);   // last row of the rectangle

    // state table
    always @(*)
    begin: state_table
        case (y_Q)
            IDLE: if (start) Y_D = DRAW; else Y_D = IDLE;
            DRAW: if (end_row & end_rect) Y_D = DONE; else Y_D = DRAW;
            DONE: Y_D = IDLE;
            default: Y_D = IDLE;
        endcase
    end

    // state flip-flops
    always @(posedge clk)
    begin: state_FFs
        if (!resetn)
            y_Q <= IDLE;
        else
            y_Q <= Y_D;
    end

    // FSM outputs, only one is ever high and it indicated what state we are in
    wire load = (y_Q == IDLE);   // keep saving the inputs only while idle
    assign plot = (y_Q == DRAW);
    assign done = (y_Q == DONE);


    //DATAPATH

    //save values based on state and clock and resetn
    reg_en #(8) RX0 (load, clk, resetn, x0,    lx0); 
    reg_en #(7) RY0 (load, clk, resetn, y0,    ly0);
    reg_en #(8) RW  (load, clk, resetn, w,     lw);
    reg_en #(7) RH  (load, clk, resetn, h,     lh);
    reg_en #(9) RC  (load, clk, resetn, color, lcolor);

    // column counter - every horizontal pixel, counts during DRAW, back to 0 at the end of every row and while idle
    count_n #(8) CX (plot, clk, resetn & ~(y_Q == IDLE) & ~(plot & end_row), cx);

    // row counter - every verticle pixel, steps at the end of each row, back to 0 after the last row and while idle
    count_n #(7) CY (plot & end_row, clk, resetn & ~(y_Q == IDLE) & ~(plot & end_row & end_rect), cy);

    //the pizel being drawn is the edge + the counter position
    assign x = lx0 + cx; 
    assign y = ly0 + cy;
    assign color_out = lcolor; 
    
endmodule
