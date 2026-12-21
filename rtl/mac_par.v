// =====================================================================
// mac_par.v                           OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : PARALLEL version - NINE multipliers working at once,
//                then an adder tree.  One new window every clock.
// PORTS        : exactly the same as mac_seq.v
//
// THE PIPELINE (a register after every step):
//   step 1:  9 multiplies           m0 .. m8
//   step 2:  add in pairs, 9 -> 5   a0 = m0+m1, a1 = m2+m3, a2 = m4+m5, a3 = m6+m7, a4 = m8
//   step 3:  5 -> 3                 b0 = a0+a1, b1 = a2+a3, b2 = a4
//   step 4:  3 -> 2                 c0 = b0+b1, c1 = b2
//   step 5:  2 -> 1                 sum = c0 + c1
// Each step does only ONE multiply or ONE add, so the clock can be fast.
// A window goes in every clock, so a result comes out every clock
// (after the first one, which takes 5 clocks).
//
// STALL: if the next block is not ready, every register holds its value
// (enable = 0), so no result is lost.
// =====================================================================
`default_nettype none
(* use_dsp = "yes" *)
module mac_par (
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
    wire enable = !out_valid || out_ready;     // move only if the output can move
    assign in_ready = enable;

    // pixels made signed (0 in front), coefficients signed
    wire signed [8:0] x0 = {1'b0, win[ 7: 0]},  x1 = {1'b0, win[15: 8]},  x2 = {1'b0, win[23:16]};
    wire signed [8:0] x3 = {1'b0, win[31:24]},  x4 = {1'b0, win[39:32]},  x5 = {1'b0, win[47:40]};
    wire signed [8:0] x6 = {1'b0, win[55:48]},  x7 = {1'b0, win[63:56]},  x8 = {1'b0, win[71:64]};
    wire signed [7:0] k0 = coeff[ 7: 0],  k1 = coeff[15: 8],  k2 = coeff[23:16];
    wire signed [7:0] k3 = coeff[31:24],  k4 = coeff[39:32],  k5 = coeff[47:40];
    wire signed [7:0] k6 = coeff[55:48],  k7 = coeff[63:56],  k8 = coeff[71:64];

    reg signed [16:0] m0, m1, m2, m3, m4, m5, m6, m7, m8;   // step 1: products
    reg signed [18:0] a0, a1, a2, a3, a4;                   // step 2
    reg signed [19:0] b0, b1, b2;                           // step 3
    reg signed [20:0] c0, c1;                               // step 4
    reg v1, v2, v3, v4;                                     // "this step holds real data"
    reg l1, l2, l3, l4;                                     // "this is the last pixel"

    always @(posedge clk) begin
        if (rst) begin
            v1 <= 0; v2 <= 0; v3 <= 0; v4 <= 0;
            out_valid <= 1'b0;
        end else if (enable) begin
            // step 1: nine multiplications at the same time
            m0 <= x0 * k0;  m1 <= x1 * k1;  m2 <= x2 * k2;
            m3 <= x3 * k3;  m4 <= x4 * k4;  m5 <= x5 * k5;
            m6 <= x6 * k6;  m7 <= x7 * k7;  m8 <= x8 * k8;
            v1 <= in_valid;   l1 <= in_last;
            // step 2: 9 -> 5
            a0 <= m0 + m1;  a1 <= m2 + m3;  a2 <= m4 + m5;  a3 <= m6 + m7;  a4 <= m8;
            v2 <= v1;         l2 <= l1;
            // step 3: 5 -> 3
            b0 <= a0 + a1;  b1 <= a2 + a3;  b2 <= a4;
            v3 <= v2;         l3 <= l2;
            // step 4: 3 -> 2
            c0 <= b0 + b1;  c1 <= b2;
            v4 <= v3;         l4 <= l3;
            // step 5: 2 -> 1
            sum <= c0 + c1;
            out_valid <= v4;  out_last <= l4;
        end
    end
endmodule
`default_nettype wire
