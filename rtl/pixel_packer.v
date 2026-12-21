// =====================================================================
// pixel_packer.v                             OWNER: team (input)
// ---------------------------------------------------------------------
// WHAT IT DOES : groups the bytes from uart_rx into colour pixels.
// INPUTS       : rx_data, rx_valid - bytes from uart_rx
// OUTPUTS      : rgb, rgb_valid    - one 24-bit pixel {R,G,B}
//                pix_addr          - pixel number (0 .. 76,799)
//                rx_active         - 1 while an image is arriving
//                rx_done           - 1 for one clock after the last pixel
//
// What the laptop sends:  A5, 5A, then R,G,B, R,G,B, ...
// The two "header" bytes mark where pixel 0 starts.  Without them, one
// lost byte would swap the colours (G read as R, ...) for the whole image.
// If the bytes stop arriving in the middle (cable pulled out), we give
// up after TIMEOUT clock cycles and wait for a new header.
// =====================================================================
`default_nettype none
module pixel_packer #(
    parameter NPIX    = 320*240,
    parameter TIMEOUT = 10_000_000      // 0.1 s at 100 MHz
)(
    input  wire        clk,
    input  wire        rst,
    input  wire [7:0]  rx_data,
    input  wire        rx_valid,
    output reg  [23:0] rgb,
    output reg         rgb_valid,
    output reg  [16:0] pix_addr,
    output reg         rx_active,
    output reg         rx_done
);
    localparam WAIT_A5 = 2'd0, WAIT_5A = 2'd1, GET_PIXELS = 2'd2;
    reg [1:0]  state;
    reg [1:0]  byte_index;    // 0 = red, 1 = green, 2 = blue
    reg [7:0]  red, green;
    reg [16:0] pixel_count;
    reg [23:0] quiet_time;    // clock cycles since the last byte

    always @(posedge clk) begin
        rgb_valid <= 1'b0;
        rx_done   <= 1'b0;
        if (rst) begin
            state      <= WAIT_A5;
            rx_active  <= 1'b0;
            quiet_time <= 0;
        end else begin
            // measure how long the line has been quiet
            if (rx_valid)                     quiet_time <= 0;
            else if (quiet_time != 24'hFFFFFF) quiet_time <= quiet_time + 1'b1;

            case (state)
            WAIT_A5:
                if (rx_valid && rx_data == 8'hA5) state <= WAIT_5A;
            WAIT_5A:
                if (rx_valid) begin
                    if (rx_data == 8'h5A) begin          // header complete
                        state       <= GET_PIXELS;
                        rx_active   <= 1'b1;
                        byte_index  <= 0;
                        pixel_count <= 0;
                    end else if (rx_data != 8'hA5)
                        state <= WAIT_A5;                // not a header, start looking again
                end
            GET_PIXELS: begin
                if (rx_valid) begin
                    if (byte_index == 0) begin
                        red        <= rx_data;
                        byte_index <= 1;
                    end else if (byte_index == 1) begin
                        green      <= rx_data;
                        byte_index <= 2;
                    end else begin                       // blue: the pixel is complete
                        rgb         <= {red, green, rx_data};
                        rgb_valid   <= 1'b1;
                        pix_addr    <= pixel_count;
                        pixel_count <= pixel_count + 1'b1;
                        byte_index  <= 0;
                        if (pixel_count == NPIX - 1) begin   // that was the last pixel
                            rx_done   <= 1'b1;
                            rx_active <= 1'b0;
                            state     <= WAIT_A5;
                        end
                    end
                end else if (quiet_time >= TIMEOUT) begin
                    rx_active <= 1'b0;                   // give up on this image
                    state     <= WAIT_A5;
                end
            end
            default: state <= WAIT_A5;
            endcase
        end
    end
endmodule
`default_nettype wire
