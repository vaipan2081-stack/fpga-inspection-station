// =====================================================================
// conv_engine.v                       OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : the complete 3x3 convolution engine:
//     pixels -> conv_window -> MAC -> conv_out -> pixels
// VARIANT = 0 : sequential MAC (1 multiplier, 9 clocks per pixel)
// VARIANT = 1 : parallel MAC   (9 multipliers, 1 clock per pixel)
// Both MACs have the same ports, so only this one number changes.
// That keeps the comparison fair.
// =====================================================================
`default_nettype none
module conv_engine #(
    parameter W       = 320,
    parameter H       = 240,
    parameter VARIANT = 1
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [71:0] coeff,
    input  wire [3:0]  shift,
    input  wire        abs_en,
    input  wire [7:0]  s_data,
    input  wire        s_valid,
    output wire        s_ready,
    output wire [7:0]  m_data,
    output wire        m_valid,
    output wire        m_last,
    input  wire        m_ready,
    output reg         done          // 1 for one clock when the last pixel leaves
);
    // pixels -> 3x3 windows
    wire [71:0] window; wire window_valid, window_ready, window_last;
    conv_window #(.W(W), .H(H)) u_win (
        .clk(clk), .rst(rst), .start(start),
        .s_data(s_data), .s_valid(s_valid), .s_ready(s_ready),
        .w_pix(window), .w_valid(window_valid), .w_ready(window_ready), .w_last(window_last));

    // windows -> sums (choose ONE of the two MACs when building)
    wire signed [20:0] sum; wire sum_valid, sum_last, sum_ready;
    generate
        if (VARIANT == 0) begin : sequential
            mac_seq u_mac (.clk(clk), .rst(rst), .win(window), .coeff(coeff),
                .in_valid(window_valid), .in_last(window_last), .in_ready(window_ready),
                .sum(sum), .out_valid(sum_valid), .out_last(sum_last), .out_ready(sum_ready));
        end else begin : parallel
            mac_par u_mac (.clk(clk), .rst(rst), .win(window), .coeff(coeff),
                .in_valid(window_valid), .in_last(window_last), .in_ready(window_ready),
                .sum(sum), .out_valid(sum_valid), .out_last(sum_last), .out_ready(sum_ready));
        end
    endgenerate

    // sums -> 8-bit pixels
    conv_out u_out (.clk(clk), .rst(rst), .sum(sum), .in_valid(sum_valid),
        .in_last(sum_last), .in_ready(sum_ready), .shift(shift), .abs_en(abs_en),
        .m_data(m_data), .m_valid(m_valid), .m_last(m_last), .m_ready(m_ready));

    always @(posedge clk) done <= !rst && m_valid && m_ready && m_last;
endmodule
`default_nettype wire
