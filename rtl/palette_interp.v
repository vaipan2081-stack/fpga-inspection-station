// =====================================================================
// palette_interp.v                    OWNER: team (display)
// ---------------------------------------------------------------------
// WHAT IT DOES : pseudo-colour.  Turns a gray level (0..255) into a
//                colour, like a heat camera.
// INPUTS       : gray - the gray level
//                pal  - 0 gray, 1 heat, 2 jet, 3 ice
// OUTPUT       : rgb444 - 4 bits each of red, green, blue (the ZedBoard
//                VGA port has 4 bits per colour)
//
// Each palette stores only 16 "anchor" colours (in palette_rom.vh,
// written by python/gen_palette_rom.py).  The gray level is split:
//   top 4 bits    -> which anchor, A           (gray / 16)
//   bottom 4 bits -> how far towards the next anchor B, in 16ths
//   colour = A + (B - A) * fraction / 16       ("linear interpolation")
// So 16 stored colours give 256 smooth ones.
// =====================================================================
`default_nettype none
module palette_interp (
    input  wire [7:0]  gray,
    input  wire [1:0]  pal,
    output wire [11:0] rgb444
);
    `include "palette_rom.vh"            // gives the function anchor(pal, index)

    wire [3:0]  index      = gray[7:4];                            // which anchor
    wire [3:0]  fraction   = gray[3:0];                            // 0..15 sixteenths
    wire [3:0]  next_index = (index == 4'd15) ? 4'd15 : index + 1'b1;
    wire [23:0] colour_a   = anchor(pal, index);                   // {R,G,B}
    wire [23:0] colour_b   = anchor(pal, next_index);

    // blend one colour channel:  a + (b - a) * fraction / 16
    // Everything is SIGNED, because (b - a) can be negative.  (Mixing
    // signed and unsigned in Verilog makes the whole thing unsigned.)
    function [7:0] blend;
        input [7:0] a, b;
        input [3:0] frac;
        reg signed [9:0]  difference;
        reg signed [14:0] scaled;
        reg signed [14:0] result;
        begin
            difference = $signed({2'b00, b}) - $signed({2'b00, a});
            scaled     = difference * $signed({1'b0, frac});
            result     = $signed({7'b0, a}) + (scaled >>> 4);      // >>> 4 = divide by 16
            blend      = result[7:0];
        end
    endfunction

    wire [7:0] red   = blend(colour_a[23:16], colour_b[23:16], fraction);
    wire [7:0] green = blend(colour_a[15:8],  colour_b[15:8],  fraction);
    wire [7:0] blue  = blend(colour_a[7:0],   colour_b[7:0],   fraction);

    assign rgb444 = {red[7:4], green[7:4], blue[7:4]};             // keep the top 4 bits
endmodule
`default_nettype wire
