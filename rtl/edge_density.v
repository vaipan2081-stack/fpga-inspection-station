// =====================================================================
// edge_density.v                    OWNER: team (control, FSM)
// ---------------------------------------------------------------------
// WHAT IT DOES : counts how many output pixels are "strong edges"
//                (value >= thr) during one convolution pass.  The FSM
//                compares the count with a limit to set the alert.
// =====================================================================
`default_nettype none
module edge_density (
    input  wire        clk,
    input  wire        clear,       // 1 for one clock at the start of a pass
    input  wire [7:0]  thr,
    input  wire [7:0]  data,
    input  wire        fire,        // a pixel came out this clock
    output reg  [16:0] count
);
    always @(posedge clk) begin
        if (clear)
            count <= 0;
        else if (fire && data >= thr)
            count <= count + 1'b1;
    end
endmodule
`default_nettype wire
