// =====================================================================
// binarize.v                        OWNER: team (processing)
// ---------------------------------------------------------------------
// WHAT IT DOES : thresholding.  Every pixel becomes pure white or black:
//                out = 255 if pixel >= thr, else 0      (thr = 128)
// One register stage with a valid/ready handshake.
// =====================================================================
`default_nettype none
module binarize (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] thr,
    input  wire [7:0] s_data,
    input  wire       s_valid,
    input  wire       s_last,
    output wire       s_ready,
    output reg  [7:0] m_data,
    output reg        m_valid,
    output reg        m_last,
    input  wire       m_ready
);
    // we can take a new pixel if our output slot is empty or being taken
    assign s_ready = !m_valid || m_ready;

    always @(posedge clk) begin
        if (rst)
            m_valid <= 1'b0;
        else if (s_ready) begin
            m_valid <= s_valid;
            m_data  <= (s_data >= thr) ? 8'd255 : 8'd0;
            m_last  <= s_last;
        end
    end
endmodule
`default_nettype wire
