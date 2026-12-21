// =====================================================================
// vga_display.v                       OWNER: team (display)
// ---------------------------------------------------------------------
// WHAT IT DOES : draws a frame buffer on a 640x480 VGA monitor.
// INPUTS       : pal     - which colour palette (switches 5-4)
//                fb_data - the gray pixel read from the frame buffer
// OUTPUTS      : fb_addr - which pixel to read
//                vga_r, vga_g, vga_b (4 bits each), vga_hs, vga_vs
//
// VGA TIMING (640x480, 60 frames per second). For every LINE the monitor expects:
//   640 visible pixels | 16 front porch | 96 HSYNC pulse | 48 back porch = 800
// and for every FRAME:
//   480 visible lines  | 10 front porch |  2 VSYNC pulse | 33 back porch = 525
// 800 x 525 x 60 = 25.2 million pixels per second.  We use 25 MHz:
// the 100 MHz clock with "pixel_tick" = 1 on every 4th clock.
// (This is a CLOCK ENABLE: no second clock, so no clock-crossing problems.)
// Both sync pulses are active-LOW (0 during the pulse).
//
// SCALING: the picture is 320x240, the screen 640x480, so every picture
// pixel is drawn as a 2x2 block:  picture x = screen x / 2,  y = screen y / 2.
//
// PIPELINE (each step happens on a pixel_tick):
//   step 0: counters x, y  -> frame buffer address
//   step 1: take the gray value; delay the sync signals by one step
//   step 2: palette colour;      delay the sync signals again -> pins
// Colour and sync go through the SAME number of steps, so they stay lined up.
// =====================================================================
`default_nettype none
module vga_display #(
    parameter IMG_W = 320,
    parameter IMG_H = 240,
    parameter AW    = 17
)(
    input  wire          clk,
    input  wire          rst,
    input  wire [1:0]    pal,
    output wire [AW-1:0] fb_addr,
    input  wire [7:0]    fb_data,
    output reg  [3:0]    vga_r,
    output reg  [3:0]    vga_g,
    output reg  [3:0]    vga_b,
    output reg           vga_hs,
    output reg           vga_vs
);
    localparam H_VISIBLE = 640, H_FRONT = 16, H_SYNC = 96, H_TOTAL = 800;
    localparam V_VISIBLE = 480, V_FRONT = 10, V_SYNC = 2,  V_TOTAL = 525;

    // ---- 25 MHz pixel tick: 1 on every 4th clock ----
    reg [1:0] divider;
    wire pixel_tick = (divider == 2'd3);
    always @(posedge clk) divider <= rst ? 2'd0 : divider + 1'b1;

    // ---- step 0: where are we on the screen? ----
    reg [9:0] x, y;
    always @(posedge clk) begin
        if (rst) begin
            x <= 0;
            y <= 0;
        end else if (pixel_tick) begin
            if (x == H_TOTAL - 1) begin
                x <= 0;
                y <= (y == V_TOTAL - 1) ? 10'd0 : y + 1'b1;
            end else
                x <= x + 1'b1;
        end
    end

    wire inside_picture = (x < 2 * IMG_W) && (y < 2 * IMG_H);
    wire visible_0 = (x < H_VISIBLE) && (y < V_VISIBLE) && inside_picture;
    wire hsync_0   = !((x >= H_VISIBLE + H_FRONT) && (x < H_VISIBLE + H_FRONT + H_SYNC));
    wire vsync_0   = !((y >= V_VISIBLE + V_FRONT) && (y < V_VISIBLE + V_FRONT + V_SYNC));
    assign fb_addr = (y >> 1) * IMG_W + (x >> 1);      // the picture pixel under (x, y)

    // ---- step 1: the gray value ----
    reg [7:0] gray_1;
    reg       visible_1, hsync_1, vsync_1;

    // ---- step 2: colour from the palette ----
    wire [11:0] colour;
    palette_interp u_pal (.gray(gray_1), .pal(pal), .rgb444(colour));

    always @(posedge clk) begin
        if (rst) begin
            visible_1 <= 0; hsync_1 <= 1; vsync_1 <= 1;
            vga_r <= 0; vga_g <= 0; vga_b <= 0;
            vga_hs <= 1; vga_vs <= 1;
        end else if (pixel_tick) begin
            // step 1
            gray_1    <= fb_data;
            visible_1 <= visible_0;
            hsync_1   <= hsync_0;
            vsync_1   <= vsync_0;
            // step 2 (black outside the visible picture)
            {vga_r, vga_g, vga_b} <= visible_1 ? colour : 12'h000;
            vga_hs <= hsync_1;
            vga_vs <= vsync_1;
        end
    end
endmodule
`default_nettype wire
