// tb_vga.v - acts like a monitor.  It watches only the VGA pins
// (hsync, vsync, r, g, b), finds where each visible pixel is from the
// sync timing, and compares it with what should be on screen.
// It also writes the captured frame to a file that python/frame_to_png.py
// turns into a picture.
`timescale 1ns/1ps
module tb_vga;
    parameter PAL = 1;
    localparam IMG_W = 320, IMG_H = 240, NPIX = IMG_W * IMG_H;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    wire [16:0] addr; wire [7:0] data, unused;
    bram_tdp #(.DEPTH(NPIX), .INIT_FILE("vectors/scene_gray.hex")) fb
        (clk, 1'b0, 17'd0, 8'd0, unused, 1'b0, addr, 8'd0, data);

    wire [3:0] r, g, b; wire hs, vs;
    vga_display #(.IMG_W(IMG_W), .IMG_H(IMG_H)) dut (
        .clk(clk), .rst(rst), .pal(PAL[1:0]), .fb_addr(addr), .fb_data(data),
        .vga_r(r), .vga_g(g), .vga_b(b), .vga_hs(hs), .vga_vs(vs));

    // what the screen should show
    reg [7:0]  img  [0:NPIX-1];
    reg [11:0] pal_gold [0:1023];

    // "monitor": count 25 MHz pixel slots after each hsync and lines after vsync
    integer hc = 0, ln = 0, frames = 0, errors = 0, checked = 0, hs_len = 0, line_len = 0;
    integer x, y, f;
    reg hs_d = 1, vs_d = 1;
    always @(posedge clk) if (dut.pixel_tick) begin
        hc = hc + 1;
        if (!hs) hs_len = hs_len + 1;
        if (hs_d && !hs) begin                      // hsync falling edge
            if (frames == 1 && ln == 100) line_len = hc;
            hc = 0; ln = ln + 1;
        end
        if (vs_d && !vs) begin ln = -1; frames = frames + 1; end
        hs_d = hs; vs_d = vs;

        // frame 2 is checked (frame 1 lets the pipeline settle)
        if (frames == 1 && hc >= 144 && hc < 144 + 640 && ln >= 34 && ln < 34 + 480) begin
            x = hc - 144; y = ln - 34;
            if ({r, g, b} !== pal_gold[PAL*256 + img[(y/2)*IMG_W + x/2]]) begin
                if (errors < 5) $display("  screen (%0d,%0d): got %h expected %h", x, y, {r,g,b},
                                         pal_gold[PAL*256 + img[(y/2)*IMG_W + x/2]]);
                errors = errors + 1;
            end
            $fwrite(f, "%03h\n", {r, g, b});
            checked = checked + 1;
        end
    end

    initial begin
        $readmemh("vectors/scene_gray.hex", img);
        $readmemh("vectors/palette_all.hex", pal_gold);
        f = $fopen("vga_frame.hex", "w");
        repeat (5) @(posedge clk); rst = 0;
        wait (frames == 2);
        $fclose(f);
        if (line_len != 800) begin $display("  line length %0d, expected 800", line_len); errors = errors + 1; end
        if (checked != 640*480) begin $display("  only %0d pixels checked", checked); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_vga: 640x480 frame correct, palette %0d, 800 pixels per line", PAL);
        else             $display("FAIL tb_vga: %0d errors", errors);
        $finish;
    end
endmodule
