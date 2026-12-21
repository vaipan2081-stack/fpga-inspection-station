// =====================================================================
// conv_window.v                       OWNER: team (convolution)
// ---------------------------------------------------------------------
// WHAT IT DOES : turns a stream of pixels (row by row) into a stream of
//                3x3 windows, one window per pixel.  Uses LINE BUFFERS.
// INPUTS       : start            - 1 for one clock before each frame
//                s_data, s_valid  - incoming pixels
//                w_ready          - the MAC can take a window
// OUTPUTS      : s_ready          - we can take a pixel
//                w_pix            - the 9 window pixels (pixel k at [8k+7:8k])
//                                   0 1 2   <- row above
//                                   3 4 5   <- 4 is the centre
//                                   6 7 8   <- row below
//                w_valid, w_last  - window ready / last window of the frame
//
// THE IDEA (line buffers)
//   A 3x3 window needs 3 rows, but pixels arrive one at a time.  So we
//   remember the last 2 rows in two small memories:
//       line1[c] = pixel at column c of the LAST row
//       line2[c] = pixel at column c of the row BEFORE that
//   When a new pixel arrives at column c, line2[c], line1[c] and the new
//   pixel form a column of 3.  We slide that column into the window
//   (everything moves one step left), then update the line buffers.
//   Every pixel is read from frame memory only ONCE.
//
// DELAY: the window is centred one row up and one column left of the
//   newest pixel, so outputs are W+1 pixels behind the inputs.  After the
//   last real pixel we push in W+1 zeros ("draining") to get the last row out.
//
// BORDERS: pixels outside the picture count as 0 ("zero padding").
// =====================================================================
`default_nettype none
module conv_window #(
    parameter W = 320,
    parameter H = 240
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire [7:0]  s_data,
    input  wire        s_valid,
    output wire        s_ready,
    output wire [71:0] w_pix,
    output reg         w_valid,
    input  wire        w_ready,
    output reg         w_last
);
    localparam integer N = W * H;

    // ---- the two line buffers (small, so they live in LUT RAM) ----
    reg [7:0] line1 [0:W-1];
    reg [7:0] line2 [0:W-1];

    // ---- the 3x3 window registers ----
    reg [7:0] w0, w1, w2;     // row above
    reg [7:0] w3, w4, w5;     // centre row (w4 = centre pixel)
    reg [7:0] w6, w7, w8;     // row below

    // ---- counters ----
    reg [17:0] pos;           // position of the incoming pixel, 0 .. N+W
    reg [8:0]  col;           // its column, 0 .. W-1
    reg [8:0]  out_col;       // column of the next window centre
    reg [7:0]  out_row;       // row of the next window centre
    reg        running;

    // ---- border flags for the window now on the output ----
    reg zero_top, zero_bottom, zero_left, zero_right;

    wire real_pixel = (pos < N);                 // after N we feed zeros (draining)
    wire out_free   = !w_valid || w_ready;       // the output slot is empty or being taken
    wire step       = running && out_free && (real_pixel ? s_valid : 1'b1);
    assign s_ready  = running && out_free && real_pixel;

    wire [7:0] new_pixel = real_pixel ? s_data : 8'd0;
    wire [7:0] above1    = line1[col];           // 1 row above the new pixel
    wire [7:0] above2    = line2[col];           // 2 rows above

    always @(posedge clk) begin
        if (rst) begin
            running <= 1'b0;
            w_valid <= 1'b0;
            w_last  <= 1'b0;
        end else if (start) begin
            running <= 1'b1;
            pos     <= 0;
            col     <= 0;
            out_col <= 0;
            out_row <= 0;
            w_valid <= 1'b0;
            w_last  <= 1'b0;
        end else begin
            if (w_valid && w_ready) w_valid <= 1'b0;     // window was taken

            if (step) begin
                // 1. update the line buffers
                line1[col] <= new_pixel;
                line2[col] <= above1;

                // 2. slide the window one step left, new column on the right
                w0 <= w1;  w1 <= w2;  w2 <= above2;
                w3 <= w4;  w4 <= w5;  w5 <= above1;
                w6 <= w7;  w7 <= w8;  w8 <= new_pixel;

                // 3. move to the next position
                col <= (col == W-1) ? 9'd0 : col + 1'b1;
                pos <= pos + 1'b1;
                if (pos == N + W) running <= 1'b0;       // all windows done

                // 4. once W+1 pixels are in, every step gives a window
                if (pos >= W + 1) begin
                    w_valid     <= 1'b1;
                    zero_top    <= (out_row == 0);
                    zero_bottom <= (out_row == H-1);
                    zero_left   <= (out_col == 0);
                    zero_right  <= (out_col == W-1);
                    w_last      <= (out_row == H-1) && (out_col == W-1);
                    if (out_col == W-1) begin
                        out_col <= 0;
                        out_row <= out_row + 1'b1;
                    end else
                        out_col <= out_col + 1'b1;
                end
            end
        end
    end

    // ---- zero padding: taps outside the picture become 0 ----
    wire [7:0] p0 = (zero_top    || zero_left ) ? 8'd0 : w0;
    wire [7:0] p1 = (zero_top                 ) ? 8'd0 : w1;
    wire [7:0] p2 = (zero_top    || zero_right) ? 8'd0 : w2;
    wire [7:0] p3 = (               zero_left ) ? 8'd0 : w3;
    wire [7:0] p4 =                                      w4;   // centre is always inside
    wire [7:0] p5 = (               zero_right) ? 8'd0 : w5;
    wire [7:0] p6 = (zero_bottom || zero_left ) ? 8'd0 : w6;
    wire [7:0] p7 = (zero_bottom              ) ? 8'd0 : w7;
    wire [7:0] p8 = (zero_bottom || zero_right) ? 8'd0 : w8;

    assign w_pix = {p8, p7, p6, p5, p4, p3, p2, p1, p0};
endmodule
`default_nettype wire
