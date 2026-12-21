// =====================================================================
// frame_reader.v                            OWNER: team (memory)
// ---------------------------------------------------------------------
// WHAT IT DOES : reads a whole frame from BRAM (address 0, 1, 2, ...)
//                and sends it out as a pixel stream.
// INPUTS       : start   - 1 for one clock: begin a new frame
//                rd_data - data coming back from the BRAM
//                m_ready - the next block can take a pixel
// OUTPUTS      : rd_addr - address sent to the BRAM
//                m_data, m_valid, m_last - the pixel stream
//                busy    - 1 until every pixel has been handed out
//
// THE HANDSHAKE: a pixel moves only on a clock edge where
//     m_valid = 1 ("I have one")  AND  m_ready = 1 ("I can take one").
//
// THE PROBLEM: BRAM answers 1 clock AFTER we give the address.  If the
// next block says "not ready" in that clock, the pixel would be lost.
// THE FIX: a small 4-slot waiting line (FIFO).  We only ask the BRAM
// for another pixel when there is surely room for it in the FIFO.
// =====================================================================
`default_nettype none
module frame_reader #(
    parameter NPIX = 320*240,
    parameter AW   = 17
)(
    input  wire          clk,
    input  wire          rst,
    input  wire          start,
    output reg  [AW-1:0] rd_addr,
    input  wire [7:0]    rd_data,
    output wire [7:0]    m_data,
    output wire          m_valid,
    input  wire          m_ready,
    output wire          m_last,
    output wire          busy
);
    reg [7:0]  fifo [0:3];      // the 4-slot waiting line
    reg [1:0]  write_ptr;       // where the next BRAM answer goes
    reg [1:0]  read_ptr;        // the pixel we are offering now
    reg [2:0]  fifo_count;      // how many pixels are waiting (0..4)
    reg        answer_coming;   // we asked the BRAM last clock
    reg        reading;         // still more addresses to ask for
    reg [AW:0] sent_count;      // pixels handed out so far

    wire pixel_taken = m_valid && m_ready;
    // ask for another pixel only if, counting the one already on its way,
    // the FIFO will still have a free slot
    wire ask_bram = reading && (fifo_count + answer_coming < 3);

    assign m_valid = (fifo_count != 0);
    assign m_data  = fifo[read_ptr];
    assign m_last  = (sent_count == NPIX - 1);
    assign busy    = reading || answer_coming || (fifo_count != 0);

    always @(posedge clk) begin
        if (rst || start) begin
            write_ptr     <= 0;
            read_ptr      <= 0;
            fifo_count    <= 0;
            answer_coming <= 0;
            sent_count    <= 0;
            rd_addr       <= 0;
            reading       <= start;          // start = begin reading, reset = stop
        end else begin
            // 1. ask the BRAM for the next address
            answer_coming <= ask_bram;
            if (ask_bram) begin
                if (rd_addr == NPIX - 1) reading <= 1'b0;   // that was the last address
                else                     rd_addr <= rd_addr + 1'b1;
            end
            // 2. the BRAM answer from last clock goes into the FIFO
            if (answer_coming) begin
                fifo[write_ptr] <= rd_data;
                write_ptr       <= write_ptr + 1'b1;
            end
            // 3. the next block took a pixel
            if (pixel_taken) begin
                read_ptr   <= read_ptr + 1'b1;
                sent_count <= sent_count + 1'b1;
            end
            fifo_count <= fifo_count + answer_coming - pixel_taken;
        end
    end
endmodule
`default_nettype wire
