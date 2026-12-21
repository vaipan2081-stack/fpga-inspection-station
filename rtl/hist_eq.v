// =====================================================================
// hist_eq.v                         OWNER: team (processing)
// ---------------------------------------------------------------------
// WHAT IT DOES : histogram equalization - spreads the gray levels of a
//                dull picture over 0..255 so it gets more contrast.
//                Needs TWO passes over the picture.
//
// PASS 1 (count):  hist[v] = how many pixels have gray level v
//     For each pixel: read hist[v], add 1, write it back.
//     The table is in LUT RAM, which reads in the same clock, so two
//     equal pixels in a row are both counted.  (With block RAM the read
//     takes one clock, and the 2nd pixel would read the old count:
//     a "read-after-write hazard".)
//
// BETWEEN PASSES (256 clocks): running total ("CDF") and the new levels
//     cdf[v] = number of pixels with level <= v
//     lut[v] = cdf[v] * 255 / NPIX
//     Dividing is expensive, but NPIX is a constant, so we multiply by
//     MULT = 255 * 2^24 / NPIX and shift right by 24 (free).
//
// PASS 2 (map):  out = lut[pixel], streamed like any other filter.
//
// OUTPUTS: table_done - 1 for one clock when the table is ready
//          lut_ready  - stays 1 while the table can be used
// =====================================================================
`default_nettype none
module hist_eq #(
    parameter NPIX = 320*240
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       start_count,   // 1 for one clock: begin pass 1
    output wire       lut_ready,
    output reg        table_done,
    input  wire       map_mode,      // 1 during pass 2
    input  wire [7:0] s_data,
    input  wire       s_valid,
    input  wire       s_last,
    output wire       s_ready,
    output reg  [7:0] m_data,
    output reg        m_valid,
    output reg        m_last,
    input  wire       m_ready
);
    localparam [63:0] MULT = (64'd255 * (64'd1 << 24) + NPIX / 2) / NPIX;   // 55,706 for 320x240
    localparam IDLE = 3'd0, CLEAR = 3'd1, COUNT = 3'd2, MAKE_TABLE = 3'd3, READY = 3'd4;

    reg [16:0] hist [0:255];     // pass 1: how many pixels of each level
    reg [7:0]  lut  [0:255];     // the new level for each old level
    reg [2:0]  state;
    reg [7:0]  level;            // 0..255, used while clearing / building the table
    reg [16:0] counted;          // pixels counted in pass 1
    reg [16:0] cdf;              // running total

    assign lut_ready = (state == READY);
    wire out_free    = !m_valid || m_ready;
    assign s_ready   = (state == COUNT) || (map_mode && state == READY && out_free);

    wire [16:0] cdf_next = cdf + hist[level];
    wire [63:0] scaled   = cdf_next * MULT;      // multiply by the constant
    wire [39:0] new_lvl  = scaled[63:24];        // then shift right by 24

    always @(posedge clk) begin
        table_done <= 1'b0;
        if (rst) begin
            state   <= IDLE;
            m_valid <= 1'b0;
        end else begin
            case (state)
            CLEAR: begin                              // hist[] = 0, one entry per clock
                hist[level] <= 0;
                level <= level + 1'b1;
                if (level == 8'd255) begin
                    state   <= COUNT;
                    counted <= 0;
                end
            end
            COUNT: begin                              // pass 1
                if (s_valid) begin
                    hist[s_data] <= hist[s_data] + 1'b1;
                    counted      <= counted + 1'b1;
                    if (counted == NPIX - 1) begin
                        state <= MAKE_TABLE;
                        level <= 0;
                        cdf   <= 0;
                    end
                end
            end
            MAKE_TABLE: begin                         // between the passes
                cdf        <= cdf_next;
                lut[level] <= (new_lvl > 255) ? 8'd255 : new_lvl[7:0];
                level      <= level + 1'b1;
                if (level == 8'd255) begin
                    state      <= READY;
                    table_done <= 1'b1;
                end
            end
            default: ;
            endcase

            if (start_count) begin                    // begin pass 1
                state <= CLEAR;
                level <= 0;
            end

            // pass 2: replace every pixel with lut[pixel]
            if (out_free) begin
                m_valid <= map_mode && state == READY && s_valid;
                m_data  <= lut[s_data];
                m_last  <= s_last;
            end
        end
    end
endmodule
`default_nettype wire
