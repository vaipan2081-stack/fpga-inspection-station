// tb_top.v - full-system test, touching ONLY the board pins.
//
// 1. power up: the frame buffers start with a picture, the auto-run happens
// 2. switches = Sobel X; send a 32x24 colour image on the UART pin
// 3. check frame buffer A (gray image) and B (Sobel result) against Python
// 4. check the edge alert LED
// 5. switch to threshold, press BTNC, check frame buffer B again
// A small image and a fast baud rate so it runs in seconds.
`timescale 1ns/1ps
module tb_top;
    parameter VARIANT = 1;
    localparam W = 32, H = 24, NPIX = W * H;
    localparam CLK_HZ = 100_000_000, BAUD = 10_000_000, CPB = CLK_HZ / BAUD;

    reg clk = 0;
    always #5 clk = ~clk;

    reg btn_c = 0, btn_d = 0;
    // sw[6]=show B, sw[5:4]=gray palette, sw[3:2]=convolution, sw[1:0]=Sobel X
    reg [6:0] sw = 7'b0_00_00_00;
    reg uart_line = 1;
    wire [3:0] r, g, b; wire hs, vs; wire [7:0] led;

    top #(.IMG_W(W), .IMG_H(H), .VARIANT(VARIANT), .CLK_HZ(CLK_HZ), .BAUD(BAUD),
          .DEBOUNCE(20), .INIT_FILE("vectors/tiny_gray.hex"), .DENSITY_LIMIT(17'd100)) dut (
        .clk_100(clk), .btn_c(btn_c), .btn_d(btn_d), .sw(sw), .uart_rx_pin(uart_line),
        .vga_r(r), .vga_g(g), .vga_b(b), .vga_hs(hs), .vga_vs(vs), .led(led));

    reg [7:0] img [0:NPIX*3-1];
    reg [7:0] gold [0:NPIX-1];
    integer i, errors = 0;

    task send_byte(input [7:0] v);
        integer k;
        begin
            uart_line = 0; repeat (CPB) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin uart_line = v[k]; repeat (CPB) @(posedge clk); end
            uart_line = 1; repeat (CPB) @(posedge clk);
        end
    endtask

    // compare a whole frame buffer with a golden file
    task check_buffer(input which, input [8*40-1:0] file, input [8*40-1:0] name);
        integer e;
        begin
            $readmemh(file, gold); e = 0;
            for (i = 0; i < NPIX; i = i + 1)
                if ((which ? dut.fb_b.mem[i] : dut.fb_a.mem[i]) !== gold[i]) e = e + 1;
            $display("  %0s: %0s (%0d mismatches)", name, e ? "FAIL" : "ok", e);
            errors = errors + e;
        end
    endtask

    initial begin
        $readmemh("vectors/tiny_rgb.hex", img);
        repeat (200) @(posedge clk);
        wait (led[2]);                                   // power-up auto run finished
        $display("  power-up auto run finished");

        send_byte(8'hA5); send_byte(8'h5A);
        for (i = 0; i < NPIX*3; i = i + 1) send_byte(img[i]);
        wait (led[0] == 0);                              // receiving finished
        wait (led[2] == 1);                              // processing finished
        repeat (10) @(posedge clk);

        check_buffer(0, "vectors/tiny_gray.hex",    "frame buffer A = grayscale");
        check_buffer(1, "vectors/conv_tiny_k0.hex", "frame buffer B = Sobel X");

        if (dut.edge_count !== 169) begin
            $display("  edge count %0d, expected 169", dut.edge_count); errors = errors + 1;
        end else $display("  edge count 169 ok");
        if (led[7] !== 1'b1) begin $display("  alert LED should be on"); errors = errors + 1; end
        else $display("  alert LED on (169 edges > limit 100)");

        // threshold, started with the RUN button
        sw = 7'b0_00_01_00;
        repeat (10) @(posedge clk);
        @(negedge clk); btn_c = 1; repeat (100) @(negedge clk); btn_c = 0; repeat (100) @(negedge clk);
        wait (led[2] == 1); repeat (10) @(posedge clk);
        check_buffer(1, "vectors/bin_tiny_t128.hex", "after BTNC: threshold");
        if (led[7] !== 1'b0) begin $display("  alert LED should be off after threshold"); errors = errors + 1; end

        if (errors == 0) $display("PASS tb_top VARIANT=%0d: full system works through the pins", VARIANT);
        else             $display("FAIL tb_top: %0d errors", errors);
        $finish;
    end

    initial begin #50_000_000; $display("FAIL tb_top: timeout"); $finish; end
endmodule
