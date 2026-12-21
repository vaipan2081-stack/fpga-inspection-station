// =====================================================================
// top.v                               OWNER: team (board, pins)
// ---------------------------------------------------------------------
// WHAT IT DOES : connects every block together and to the ZedBoard
//                pins (the pin numbers are in constraints/zedboard.xdc).
//                There is no logic of its own here except reset, the
//                power-up auto run, the switch synchronizer and LEDs.
// =====================================================================
//
// Data path:
//   UART pin -> uart_rx -> pixel_packer -> rgb2gray -> frame buffer A
//   frame buffer A -> proc_pipeline (chosen filter) -> frame buffer B
//   frame buffer A or B -> vga_display (palette) -> VGA pins
// Control:
//   control_fsm decides when to run, freezes the switch settings and
//   raises the edge alert (LED 7).
//
// Switches:
//   sw[1:0]  filter:    0 Sobel X, 1 Sobel Y, 2 Gaussian, 3 Sharpen
//   sw[3:2]  operation: 0 convolution, 1 threshold, 2 histogram EQ, 3 copy
//   sw[5:4]  palette:   0 gray, 1 heat, 2 jet, 3 ice
//   sw[6]    0 = show the processed image (B), 1 = show the original (A)
// Buttons:
//   BTNC = run again with the current switches      BTND = reset
// LEDs:
//   0 receiving  1 processing  2 done  3 UART error  6:4 FSM state  7 EDGE ALERT
`default_nettype none
module top #(
    parameter IMG_W     = 320,
    parameter IMG_H     = 240,
    parameter VARIANT   = 1,                  // 0 = sequential MAC, 1 = parallel MAC
    parameter CLK_HZ    = 100_000_000,
    parameter BAUD      = 115_200,
    parameter DEBOUNCE  = 1_000_000,          // 10 ms
    parameter INIT_FILE = "scene_gray.mem",   // picture shown at power-up
    parameter [16:0] DENSITY_LIMIT   = (IMG_W * IMG_H) / 32,  // about 3% of the pixels (Sobel X max)
    parameter [16:0] DENSITY_MIN     = 17'd0,                 // inspection window: Sobel X min (0 = off)
    parameter [16:0] DENSITY_LIMIT_Y = DENSITY_LIMIT,         // Sobel Y max
    parameter [16:0] DENSITY_MIN_Y   = DENSITY_MIN            // Sobel Y min
)(
    input  wire       clk_100,
    input  wire       btn_c,
    input  wire       btn_d,
    input  wire [6:0] sw,
    input  wire       uart_rx_pin,
    output wire [3:0] vga_r, vga_g, vga_b,
    output wire       vga_hs, vga_vs,
    output wire [7:0] led
);
    localparam NPIX = IMG_W * IMG_H;
    localparam AW   = 17;
    wire clk = clk_100;

    // ---------------- reset, button, switches ----------------
    wire rst_btn, rst_press, run_level, run_press;
    debounce #(.STABLE(DEBOUNCE)) db_d (.clk(clk), .btn(btn_d), .level(rst_btn),   .press(rst_press));
    debounce #(.STABLE(DEBOUNCE)) db_c (.clk(clk), .btn(btn_c), .level(run_level), .press(run_press));

    // power-on reset: hold reset for the first 16 clock cycles
    reg [4:0] por = 0;
    always @(posedge clk) if (!por[4]) por <= por + 1'b1;
    wire rst = !por[4] || rst_btn;

    // run once by itself right after reset, so the screen shows a result
    reg auto_run, rst_d;
    always @(posedge clk) begin rst_d <= rst; auto_run <= rst_d && !rst; end

    // switches are not timed to our clock: 2-flip-flop synchronizer
    reg [6:0] sw_s1, sw_s;
    always @(posedge clk) begin sw_s1 <= sw; sw_s <= sw_s1; end

    // ---------------- input path ----------------
    wire [7:0] rx_data; wire rx_valid, rx_err;
    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx (
        .clk(clk), .rst(rst), .rx(uart_rx_pin), .data(rx_data), .valid(rx_valid), .err(rx_err));

    wire [23:0] rgb; wire rgb_valid, rx_active, rx_done; wire [16:0] pix_addr;
    pixel_packer #(.NPIX(NPIX), .TIMEOUT(CLK_HZ / 10)) u_pack (
        .clk(clk), .rst(rst), .rx_data(rx_data), .rx_valid(rx_valid),
        .rgb(rgb), .rgb_valid(rgb_valid), .pix_addr(pix_addr),
        .rx_active(rx_active), .rx_done(rx_done));

    wire [7:0] gray; wire gray_valid; wire [16:0] gray_addr;
    rgb2gray u_gray (.clk(clk), .rgb(rgb), .in_valid(rgb_valid), .in_addr(pix_addr),
        .gray(gray), .out_valid(gray_valid), .out_addr(gray_addr));

    // ---------------- control ----------------
    wire [1:0] op, kernel; wire hist_pass, start, alert, busy, done_flag;
    wire [2:0] fsm_state; wire pass_done; wire [16:0] edge_count; wire [1:0] fail_reason;
    wire [71:0] coeff; wire [3:0] shift; wire abs_en;
    kernel_table u_kt (.sel(kernel), .coeff(coeff), .shift(shift), .abs_en(abs_en));

    control_fsm #(.DENSITY_LIMIT(DENSITY_LIMIT), .DENSITY_MIN(DENSITY_MIN),
                  .DENSITY_LIMIT_Y(DENSITY_LIMIT_Y), .DENSITY_MIN_Y(DENSITY_MIN_Y)) u_fsm (
        .clk(clk), .rst(rst), .rx_active(rx_active), .rx_done(rx_done),
        .btn_run(run_press || auto_run), .sw_op(sw_s[3:2]), .sw_kernel(sw_s[1:0]),
        .pass_done(pass_done), .edge_count(edge_count), .edge_kernel(abs_en),
        .op(op), .kernel(kernel), .hist_pass(hist_pass), .start(start), .alert(alert),
        .reason(fail_reason), .busy(busy), .done_flag(done_flag), .state(fsm_state));

    // ---------------- frame buffers and processing ----------------
    wire [AW-1:0] pa_addr, pb_addr, vga_addr; wire [7:0] a_dout, b_dout, a_vga, b_vga;
    wire          pb_we; wire [7:0] pb_data;

    // buffer A, port A is shared: the UART path writes, the filter reads
    bram_tdp #(.DEPTH(NPIX), .AW(AW), .INIT_FILE(INIT_FILE)) fb_a (
        .clk(clk),
        .we_a(gray_valid), .addr_a(gray_valid ? gray_addr : pa_addr), .din_a(gray), .dout_a(a_dout),
        .we_b(1'b0), .addr_b(vga_addr), .din_b(8'd0), .dout_b(a_vga));

    bram_tdp #(.DEPTH(NPIX), .AW(AW), .INIT_FILE(INIT_FILE)) fb_b (
        .clk(clk),
        .we_a(pb_we), .addr_a(pb_addr), .din_a(pb_data), .dout_a(b_dout),
        .we_b(1'b0), .addr_b(vga_addr), .din_b(8'd0), .dout_b(b_vga));

    proc_pipeline #(.W(IMG_W), .H(IMG_H), .VARIANT(VARIANT), .AW(AW)) u_proc (
        .clk(clk), .rst(rst), .start(start), .op(op), .hist_pass(hist_pass),
        .coeff(coeff), .shift(shift), .abs_en(abs_en), .bin_thr(8'd128), .edge_thr(8'd128),
        .a_addr(pa_addr), .a_data(a_dout), .b_we(pb_we), .b_addr(pb_addr), .b_data(pb_data),
        .done(pass_done), .edge_count(edge_count));

    // ---------------- display ----------------
    vga_display #(.IMG_W(IMG_W), .IMG_H(IMG_H), .AW(AW)) u_vga (
        .clk(clk), .rst(rst), .pal(sw_s[5:4]), .fb_addr(vga_addr),
        .fb_data(sw_s[6] ? a_vga : b_vga),
        .vga_r(vga_r), .vga_g(vga_g), .vga_b(vga_b), .vga_hs(vga_hs), .vga_vs(vga_vs));

    // ---------------- LEDs ----------------
    // UART error light: on after a bad stop bit, cleared when a new image starts
    reg uart_err, rx_active_d;
    always @(posedge clk) begin
        rx_active_d <= rx_active;
        if (rst || (rx_active && !rx_active_d)) uart_err <= 1'b0;
        else if (rx_err)                         uart_err <= 1'b1;
    end
    assign led = {alert, fsm_state, uart_err, done_flag, busy, rx_active};
endmodule
`default_nettype wire
