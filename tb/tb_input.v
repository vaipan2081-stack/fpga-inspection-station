// tb_input.v - tests the whole input path:
//   serial bits -> uart_rx -> pixel_packer -> rgb2gray -> BRAM
// It sends a 32x24 colour image exactly the way the laptop will (a junk
// byte, then the A5 5A header, then R,G,B bytes) and checks every gray
// pixel in the BRAM against the Python model.
`timescale 1ns/1ps
module tb_input;
    localparam W = 32, H = 24, NPIX = W*H;
    localparam CLK_HZ = 100_000_000, BAUD = 10_000_000;   // fast baud so the test is quick
    localparam CPB = CLK_HZ / BAUD;                        // clock cycles per bit

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;                                  // 100 MHz

    reg  rx_line = 1'b1;
    wire [7:0] rx_data; wire rx_valid, rx_err;
    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) urx (clk, rst, rx_line, rx_data, rx_valid, rx_err);

    wire [23:0] rgb; wire rgb_valid, rx_active, rx_done; wire [16:0] paddr;
    pixel_packer #(.NPIX(NPIX), .TIMEOUT(100000)) pk (clk, rst, rx_data, rx_valid,
        rgb, rgb_valid, paddr, rx_active, rx_done);

    wire [7:0] gray; wire gvalid; wire [16:0] gaddr;
    rgb2gray g2 (clk, rgb, rgb_valid, paddr, gray, gvalid, gaddr);

    reg  [16:0] chk_addr = 0;
    wire [7:0]  ram_out, unused;
    bram_tdp #(.DEPTH(NPIX)) fb (clk, gvalid, gaddr, gray, unused,
                                 1'b0, chk_addr, 8'd0, ram_out);

    reg [7:0] img  [0:NPIX*3-1];
    reg [7:0] gold [0:NPIX-1];
    integer i, errors = 0, frame_errs = 0, dones = 0;

    // send one byte as serial bits: start bit, 8 data bits (LSB first), stop bit
    task send_byte(input [7:0] b);
        integer k;
        begin
            rx_line = 0; repeat (CPB) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rx_line = b[k]; repeat (CPB) @(posedge clk);
            end
            rx_line = 1; repeat (CPB) @(posedge clk);
        end
    endtask

    always @(posedge clk) begin
        if (rx_err)  frame_errs = frame_errs + 1;
        if (rx_done) dones = dones + 1;
    end

    initial begin
        $readmemh("vectors/tiny_rgb.hex", img);
        $readmemh("vectors/tiny_gray.hex", gold);
        repeat (5) @(posedge clk); rst = 0;

        send_byte(8'h33);                                  // junk: must be ignored
        send_byte(8'hA5); send_byte(8'h5A);                // header
        for (i = 0; i < NPIX*3; i = i + 1) send_byte(img[i]);
        repeat (20) @(posedge clk);

        for (i = 0; i < NPIX; i = i + 1) begin
            chk_addr = i; @(posedge clk); #1;
            if (ram_out !== gold[i]) begin
                if (errors < 10) $display("  pixel %0d: got %0d expected %0d", i, ram_out, gold[i]);
                errors = errors + 1;
            end
        end
        if (dones != 1)      begin $display("  rx_done pulsed %0d times", dones); errors = errors + 1; end
        if (frame_errs != 0) begin $display("  %0d UART framing errors", frame_errs); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_input: %0d pixels received over UART and converted to gray", NPIX);
        else             $display("FAIL tb_input: %0d errors", errors);
        $finish;
    end
endmodule
