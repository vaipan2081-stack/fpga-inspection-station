// =====================================================================
// rgb2gray.v                                 OWNER: team (input)
// ---------------------------------------------------------------------
// WHAT IT DOES : turns one colour pixel into one gray byte.
// INPUTS       : rgb, in_valid, in_addr    (from pixel_packer)
// OUTPUTS      : gray, out_valid, out_addr (2 clock cycles later)
//
//   gray = 0.299 R + 0.587 G + 0.114 B
// The FPGA has no cheap decimals, so we multiply every weight by 256:
//   0.299*256 = 77    0.587*256 = 150    0.114*256 = 29
//   gray = (77 R + 150 G + 29 B) / 256
// Dividing by 256 = taking bits [15:8] of the sum: it costs no logic.
// 77 + 150 + 29 = 256, so pure white (255,255,255) gives exactly 255.
//
// Two pipeline steps: multiply, then add.  The address travels along
// with the data so both come out at the same time.
// =====================================================================
`default_nettype none
module rgb2gray (
    input  wire        clk,
    input  wire [23:0] rgb,
    input  wire        in_valid,
    input  wire [16:0] in_addr,
    output reg  [7:0]  gray,
    output reg         out_valid,
    output reg  [16:0] out_addr
);
    wire [7:0] r = rgb[23:16];
    wire [7:0] g = rgb[15:8];
    wire [7:0] b = rgb[7:0];

    // step 1: the three multiplications (largest: 150*255 = 38,250, fits 16 bits)
    reg [15:0] r_part, g_part, b_part;
    reg        valid_1;
    reg [16:0] addr_1;
    always @(posedge clk) begin
        r_part  <= 8'd77  * r;
        g_part  <= 8'd150 * g;
        b_part  <= 8'd29  * b;
        valid_1 <= in_valid;
        addr_1  <= in_addr;
    end

    // step 2: add up and divide by 256 (keep bits 15..8)
    wire [17:0] sum = r_part + g_part + b_part;   // largest: 256*255 = 65,280
    always @(posedge clk) begin
        gray      <= sum[15:8];
        out_valid <= valid_1;
        out_addr  <= addr_1;
    end
endmodule
`default_nettype wire
