// =====================================================================
// frame_writer.v                            OWNER: team (memory)
// ---------------------------------------------------------------------
// WHAT IT DOES : takes a pixel stream and writes it into BRAM at
//                addresses 0, 1, 2, ... (frame buffer B).
// INPUTS       : start          - 1 for one clock: begin a new frame
//                s_data, s_valid - the pixel stream
// OUTPUTS      : s_ready        - always 1 (BRAM can take a write every clock)
//                we, wr_addr, wr_data - the BRAM write port
//                done           - 1 for one clock after the last pixel
// =====================================================================
`default_nettype none
module frame_writer #(
    parameter NPIX = 320*240,
    parameter AW   = 17
)(
    input  wire          clk,
    input  wire          rst,
    input  wire          start,
    input  wire [7:0]    s_data,
    input  wire          s_valid,
    output wire          s_ready,
    output reg           we,
    output reg  [AW-1:0] wr_addr,
    output reg  [7:0]    wr_data,
    output reg           done
);
    reg [AW:0] count;              // pixels written so far
    assign s_ready = 1'b1;

    always @(posedge clk) begin
        we   <= 1'b0;
        done <= 1'b0;
        if (rst || start) begin
            count <= 0;
        end else if (s_valid && count < NPIX) begin
            we      <= 1'b1;
            wr_addr <= count[AW-1:0];
            wr_data <= s_data;
            count   <= count + 1'b1;
            if (count == NPIX - 1) done <= 1'b1;
        end
    end
endmodule
`default_nettype wire
