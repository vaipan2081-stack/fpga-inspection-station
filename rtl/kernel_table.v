// =====================================================================
// kernel_table.v                      OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : gives the 9 filter numbers for the filter chosen by
//                switches 1-0.  "Runtime-loadable": changing the filter
//                only changes these numbers, no new bitstream needed.
// INPUT        : sel    - 0 Sobel X, 1 Sobel Y, 2 Gaussian, 3 Sharpen
// OUTPUTS      : coeff  - 9 signed 8-bit numbers (number k at [8k+7:8k])
//                shift  - divide the sum by 2^shift (Gaussian: 4 -> /16)
//                abs_en - 1 for the two edge filters (take |sum|)
//
//   Sobel X        Sobel Y        Gaussian (/16)   Sharpen
//   -1  0  1       -1 -2 -1        1  2  1          0 -1  0
//   -2  0  2        0  0  0        2  4  2         -1  5 -1
//   -1  0  1        1  2  1        1  2  1          0 -1  0
// =====================================================================
`default_nettype none
module kernel_table (
    input  wire [1:0]  sel,
    output wire [71:0] coeff,
    output wire [3:0]  shift,
    output wire        abs_en
);
    // pack 9 numbers written in reading order (top-left first):
    // the first number goes in bits [7:0], the last in [71:64]
    function [71:0] k9;
        input signed [7:0] a, b, c, d, e, f, g, h, i;
        k9 = {i, h, g, f, e, d, c, b, a};
    endfunction

    localparam [71:0] SOBEL_X  = k9(-1, 0, 1,  -2, 0, 2,  -1, 0, 1);
    localparam [71:0] SOBEL_Y  = k9(-1,-2,-1,   0, 0, 0,   1, 2, 1);
    localparam [71:0] GAUSSIAN = k9( 1, 2, 1,   2, 4, 2,   1, 2, 1);
    localparam [71:0] SHARPEN  = k9( 0,-1, 0,  -1, 5,-1,   0,-1, 0);

    assign coeff  = (sel == 2'd0) ? SOBEL_X  :
                    (sel == 2'd1) ? SOBEL_Y  :
                    (sel == 2'd2) ? GAUSSIAN : SHARPEN;
    assign shift  = (sel == 2'd2) ? 4'd4 : 4'd0;        // only Gaussian divides (by 16)
    assign abs_en = (sel == 2'd0) || (sel == 2'd1);     // the two edge filters
endmodule
`default_nettype wire
