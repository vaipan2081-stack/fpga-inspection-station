// tb_palette.v - every gray level (256) through every palette (4),
// compared with the Python golden table.
`timescale 1ns/1ps
module tb_palette;
    reg [7:0] gray; reg [1:0] pal; wire [11:0] rgb;
    palette_interp dut (.gray(gray), .pal(pal), .rgb444(rgb));
    reg [11:0] gold [0:1023];
    integer p, v, errors = 0;
    initial begin
        $readmemh("vectors/palette_all.hex", gold);
        for (p = 0; p < 4; p = p + 1)
            for (v = 0; v < 256; v = v + 1) begin
                pal = p; gray = v; #1;
                if (rgb !== gold[p*256 + v]) begin
                    if (errors < 10) $display("  pal %0d gray %0d: got %h expected %h", p, v, rgb, gold[p*256+v]);
                    errors = errors + 1;
                end
            end
        if (errors == 0) $display("PASS tb_palette: 1024 colours match");
        else             $display("FAIL tb_palette: %0d errors", errors);
        $finish;
    end
endmodule
