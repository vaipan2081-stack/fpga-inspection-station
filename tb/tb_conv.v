// tb_conv.v - self-checking test for conv_engine.
//
// For each of the 4 kernels:
//   * feed the input image as a pixel stream
//   * collect every output pixel
//   * compare with the Python golden output (must match EXACTLY)
// With STALL=1 both the sender and receiver pause at random, to prove
// the handshakes never drop or duplicate a pixel.
// With STALL=0 it also measures cycles per frame and latency.
//
// Run with e.g.  -Ptb_conv.W=16 -Ptb_conv.H=12 -Ptb_conv.VARIANT=0
`timescale 1ns/1ps
module tb_conv;
    parameter W = 16, H = 12, VARIANT = 1, STALL = 1;
    parameter IMG = "small";                   // "small" or "scene"
    localparam NPIX = W * H;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg  [1:0] ksel = 0;
    wire [71:0] coeff; wire [3:0] shift; wire abs_en;
    kernel_table kt (.sel(ksel), .coeff(coeff), .shift(shift), .abs_en(abs_en));

    reg        start = 0;
    reg  [7:0] s_data; reg s_valid = 0; wire s_ready;
    wire [7:0] m_data; wire m_valid, m_last; reg m_ready = 0; wire done;
    conv_engine #(.W(W), .H(H), .VARIANT(VARIANT)) dut (
        .clk(clk), .rst(rst), .start(start), .coeff(coeff), .shift(shift), .abs_en(abs_en),
        .s_data(s_data), .s_valid(s_valid), .s_ready(s_ready),
        .m_data(m_data), .m_valid(m_valid), .m_last(m_last), .m_ready(m_ready), .done(done));

    reg [7:0] img  [0:NPIX-1];
    reg [7:0] gold [0:NPIX-1];

    integer sent, got, errors, total_errors = 0, k;
    integer t_start, t_first_in, t_first_out, t_end;
    reg     running = 0;
    reg     s_ready_at_edge = 0;

    // ---- sender: drive inputs on the falling edge (avoids races) ----
    always @(negedge clk) begin
        if (running && sent < NPIX) begin
            if (!s_valid || s_ready_at_edge) begin
                if (!STALL || ($random & 3) != 0) begin
                    s_valid <= 1; s_data <= img[sent];
                end else s_valid <= 0;
            end
        end else s_valid <= 0;
        m_ready <= running && (!STALL || ($random & 3) != 0);
    end

    // remember what happened at the last rising edge
    always @(posedge clk) begin
        s_ready_at_edge <= 0;
        if (s_valid && s_ready) begin
            if (sent == 0) t_first_in = $time;
            sent = sent + 1;
            s_ready_at_edge <= 1;
        end
        if (m_valid && m_ready) begin
            if (got == 0) t_first_out = $time;
            if (m_data !== gold[got]) begin
                if (errors < 5) $display("    pixel %0d (row %0d col %0d): got %0d expected %0d",
                                         got, got / W, got % W, m_data, gold[got]);
                errors = errors + 1;
            end
            if (m_last !== (got == NPIX - 1)) begin
                $display("    m_last wrong at pixel %0d", got); errors = errors + 1;
            end
            got = got + 1;
        end
    end

    initial begin
        if (IMG == "small") $readmemh("vectors/small_gray.hex", img);
        else                $readmemh("vectors/scene_gray.hex", img);
        repeat (3) @(posedge clk); rst = 0;

        for (k = 0; k < 4; k = k + 1) begin
            if (IMG == "small") $readmemh($sformatf("vectors/conv_small_k%0d.hex", k), gold);
            else                $readmemh($sformatf("vectors/conv_scene_k%0d.hex", k), gold);
            @(negedge clk);
            ksel = k; sent = 0; got = 0; errors = 0;
            start = 1; @(negedge clk); start = 0;
            t_start = $time; running = 1;
            wait (got == NPIX);
            t_end = $time; running = 0;
            repeat (5) @(negedge clk);
            if (sent != NPIX) begin $display("    sent %0d of %0d", sent, NPIX); errors = errors + 1; end
            $display("  kernel %0d: %0s  (%0d mismatches)", k, errors ? "FAIL" : "ok", errors);
            if (!STALL && k == 0)
                $display("  timing: %0d cycles per frame, %.2f cycles/pixel, first-in to first-out %0d cycles",
                         (t_end - t_start) / 10, (t_end - t_start) / 10.0 / NPIX, (t_first_out - t_first_in) / 10);
            total_errors = total_errors + errors;
        end
        if (total_errors == 0) $display("PASS tb_conv VARIANT=%0d %0dx%0d stall=%0d: all 4 kernels bit-exact", VARIANT, W, H, STALL);
        else                   $display("FAIL tb_conv VARIANT=%0d: %0d errors", VARIANT, total_errors);
        $finish;
    end
endmodule
