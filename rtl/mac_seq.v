// =====================================================================
// mac_seq.v                           OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : SEQUENTIAL version - ONE multiplier, used 9 times.
//                Computes  sum = p0*k0 + p1*k1 + ... + p8*k8
//                one product per clock, so 9 clocks per pixel.
// INPUTS       : win   - 9 pixels (unsigned, pixel k at [8k+7:8k])
//                coeff - 9 coefficients (signed), same packing
//                in_valid, in_last  - a window is offered
//                out_ready          - the next block can take the sum
// OUTPUTS      : in_ready  - we can take a new window (0 while busy)
//                sum       - the 21-bit signed result
//                out_valid, out_last
//
// CRITICAL PATH (the slowest path, it limits the clock speed):
//   tap counter -> pick pixel + coefficient -> multiply -> add -> acc
// all inside one clock cycle.
// =====================================================================
`default_nettype none
(* use_dsp = "yes" *)
module mac_seq (
    input  wire               clk,
    input  wire               rst,
    input  wire [71:0]        win,
    input  wire [71:0]        coeff,
    input  wire               in_valid,
    input  wire               in_last,
    output wire               in_ready,
    output reg  signed [20:0] sum,
    output reg                out_valid,
    output reg                out_last,
    input  wire               out_ready
);
    reg               busy;          // working on a window
    reg [3:0]         tap;           // which of the 9 taps (0..8)
    reg [71:0]        window;        // a copy of the window we are working on
    reg               window_last;
    reg signed [20:0] acc;           // the running total

    // pick tap number "tap" out of the 9 (each is 8 bits wide)
    wire [7:0]        pixel = window[8*tap +: 8];
    wire signed [7:0] k     = coeff[8*tap +: 8];

    // The pixel is unsigned (0..255).  Put a 0 in front so the signed
    // multiply treats 255 as +255, not as -1.
    wire signed [16:0] product = $signed({1'b0, pixel}) * k;

    wire last_tap     = (tap == 4'd8);
    wire result_free  = !out_valid || out_ready;        // the output slot is free
    wire do_step      = busy && (!last_tap || result_free);
    // take a new window when idle, or in the same clock we finish the last tap
    assign in_ready   = !busy || (last_tap && result_free);

    always @(posedge clk) begin
        if (rst) begin
            busy      <= 1'b0;
            out_valid <= 1'b0;
            tap       <= 0;
        end else begin
            if (out_valid && out_ready) out_valid <= 1'b0;   // result was taken

            if (do_step) begin
                if (last_tap) begin                 // 9th product: finished
                    sum       <= acc + product;
                    out_valid <= 1'b1;
                    out_last  <= window_last;
                    busy      <= 1'b0;
                end else begin                      // add one product, next tap
                    acc <= acc + product;
                    tap <= tap + 1'b1;
                end
            end

            if (in_valid && in_ready) begin         // take a new window
                window      <= win;
                window_last <= in_last;
                busy        <= 1'b1;
                tap         <= 0;
                acc         <= 0;
            end
        end
    end
endmodule
`default_nettype wire
