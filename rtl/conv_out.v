// =====================================================================
// conv_out.v                          OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : turns the 21-bit signed sum into an 8-bit pixel.
//   1. round and divide:  (sum + half) >>> shift    (shift 4 = divide by 16)
//   2. absolute value (only for the edge filters)
//   3. clamp to 0..255   (below 0 -> 0, above 255 -> 255)
// INPUTS  : sum, in_valid, in_last, shift, abs_en, m_ready
// OUTPUTS : in_ready, m_data, m_valid, m_last   (one register stage)
// =====================================================================
`default_nettype none
module conv_out (
    input  wire               clk,
    input  wire               rst,
    input  wire signed [20:0] sum,
    input  wire               in_valid,
    input  wire               in_last,
    output wire               in_ready,
    input  wire [3:0]         shift,
    input  wire               abs_en,
    output reg  [7:0]         m_data,
    output reg                m_valid,
    output reg                m_last,
    input  wire               m_ready
);
    assign in_ready = !m_valid || m_ready;

    // 1. round: add half of the divisor first (shift 4 -> add 8)
    wire signed [20:0] half    = (shift == 0) ? 21'sd0 : (21'sd1 <<< (shift - 1'b1));
    // ">>>" is the SIGNED shift: negative numbers stay negative
    wire signed [20:0] divided = (sum + half) >>> shift;
    // 2. absolute value for edge filters
    wire signed [20:0] magnitude = (abs_en && divided < 0) ? -divided : divided;
    // 3. clamp
    wire [7:0] pixel = (magnitude < 0)   ? 8'd0   :
                       (magnitude > 255) ? 8'd255 : magnitude[7:0];

    always @(posedge clk) begin
        if (rst)
            m_valid <= 1'b0;
        else if (in_ready) begin
            m_valid <= in_valid;
            m_data  <= pixel;
            m_last  <= in_last;
        end
    end
endmodule
`default_nettype wire
