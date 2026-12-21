// tb_reader.v - frame_reader -> (random stalls) -> frame_writer.
// The receiver says "not ready" at random times.  If the handshake logic
// is wrong, pixels get lost or repeated, and the copy will not match.
`timescale 1ns/1ps
module tb_reader;
    localparam NPIX = 16*12;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    wire [16:0] ra; wire [7:0] rd, unused_a, unused_b;
    reg  start = 0;
    bram_tdp #(.DEPTH(NPIX), .INIT_FILE("vectors/small_gray.hex")) src
        (clk, 1'b0, ra, 8'd0, rd, 1'b0, 17'd0, 8'd0, unused_a);

    wire [7:0] md; wire mv, ml, busy;
    reg  rnd_ready = 0;
    frame_reader #(.NPIX(NPIX)) rdr (clk, rst, start, ra, rd, md, mv, rnd_ready, ml, busy);

    wire we, wdone, sr; wire [16:0] wa; wire [7:0] wd;
    frame_writer #(.NPIX(NPIX)) wr (clk, rst, start, md, mv & rnd_ready, sr, we, wa, wd, wdone);

    reg [16:0] chk = 0; wire [7:0] dst_out;
    bram_tdp #(.DEPTH(NPIX)) dst (clk, we, wa, wd, unused_b, 1'b0, chk, 8'd0, dst_out);

    always @(posedge clk) rnd_ready <= ($random & 3) != 0;    // ready 75% of the time

    reg [7:0] gold [0:NPIX-1];
    integer i, errors = 0, lasts = 0;
    always @(posedge clk) if (mv && rnd_ready && ml) lasts = lasts + 1;

    initial begin
        $readmemh("vectors/small_gray.hex", gold);
        repeat (3) @(posedge clk); rst = 0;
        @(negedge clk); start = 1; @(negedge clk); start = 0;
        wait (wdone); repeat (5) @(posedge clk);
        for (i = 0; i < NPIX; i = i + 1) begin
            chk = i; @(posedge clk); #1;
            if (dst_out !== gold[i]) begin
                if (errors < 10) $display("  pixel %0d: got %0d expected %0d", i, dst_out, gold[i]);
                errors = errors + 1;
            end
        end
        if (lasts != 1) begin $display("  m_last seen %0d times", lasts); errors = errors + 1; end
        if (busy)       begin $display("  reader still busy"); errors = errors + 1; end
        if (errors == 0) $display("PASS tb_reader: %0d pixels copied with random stalls", NPIX);
        else             $display("FAIL tb_reader: %0d errors", errors);
        $finish;
    end
endmodule
