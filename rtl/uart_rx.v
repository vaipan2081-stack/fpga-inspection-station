// =====================================================================
// uart_rx.v                                  OWNER: team (input)
// ---------------------------------------------------------------------
// WHAT IT DOES : receives bytes from the laptop on one serial wire.
// INPUT        : rx    - the UART pin (idles at 1)
// OUTPUTS      : data  - the byte that just arrived
//                valid - 1 for one clock when "data" is a new byte
//                err   - 1 for one clock if the stop bit was wrong
//
// One byte on the wire (8N1): start bit (0), 8 data bits (lowest bit
// first), stop bit (1).  Each bit lasts CLKS_PER_BIT clock cycles:
// 100,000,000 / 115,200 = 868 cycles.
// We read each bit in its MIDDLE, where the signal is most stable.
// =====================================================================
`default_nettype none
module uart_rx #(
    parameter CLK_HZ = 100_000_000,
    parameter BAUD   = 115_200
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid,
    output reg        err
);
    localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;   // 868
    localparam integer HALF_BIT     = CLKS_PER_BIT / 2; // 434

    // ---- 2-flip-flop synchronizer -----------------------------------
    // The pin changes at random times, not in step with our clock, so
    // the first flip-flop may go "metastable".  The second one gives it
    // a full clock cycle to settle.  Only rx_safe is used below.
    reg rx_meta = 1'b1, rx_safe = 1'b1;
    always @(posedge clk) begin
        rx_meta <= rx;
        rx_safe <= rx_meta;
    end

    // ---- state machine ----------------------------------------------
    localparam IDLE = 2'd0, START = 2'd1, DATA = 2'd2, STOP = 2'd3;
    reg [1:0]  state;
    reg [15:0] tick;        // counts clock cycles inside one bit
    reg [2:0]  bit_index;   // which data bit (0..7)
    reg [7:0]  shift_reg;   // the byte being built

    always @(posedge clk) begin
        valid <= 1'b0;                       // pulses last one clock only
        err   <= 1'b0;
        if (rst) begin
            state <= IDLE;
            tick  <= 0;
        end else begin
            case (state)
            IDLE: begin                      // wait for the start bit (line goes 0)
                tick <= 0;
                if (rx_safe == 1'b0) state <= START;
            end
            START: begin                     // wait half a bit -> middle of start bit
                if (tick == HALF_BIT - 1) begin
                    tick <= 0;
                    if (rx_safe == 1'b0) begin   // still 0: a real start bit
                        state     <= DATA;
                        bit_index <= 0;
                    end else
                        state <= IDLE;           // it was only a glitch
                end else
                    tick <= tick + 1'b1;
            end
            DATA: begin                      // one full bit later = middle of the next bit
                if (tick == CLKS_PER_BIT - 1) begin
                    tick      <= 0;
                    shift_reg <= {rx_safe, shift_reg[7:1]};   // lowest bit comes first
                    if (bit_index == 3'd7) state <= STOP;
                    bit_index <= bit_index + 1'b1;
                end else
                    tick <= tick + 1'b1;
            end
            STOP: begin                      // the stop bit must be 1
                if (tick == CLKS_PER_BIT - 1) begin
                    tick  <= 0;
                    state <= IDLE;
                    if (rx_safe == 1'b1) begin
                        data  <= shift_reg;
                        valid <= 1'b1;
                    end else
                        err <= 1'b1;
                end else
                    tick <= tick + 1'b1;
            end
            endcase
        end
    end
endmodule
`default_nettype wire
