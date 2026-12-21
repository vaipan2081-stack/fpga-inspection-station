// tb_proc.v - tests control_fsm + proc_pipeline + both frame buffers.
// Frame buffer A is preloaded with a gray image.  For each setting we
// "press RUN", wait for the FSM to finish, then compare frame buffer B
// with the Python golden output.  Also checks the edge count and alert.
`timescale 1ns/1ps
module tb_proc;
    parameter W = 32, H = 24, VARIANT = 1;
    parameter IMG = "tiny";                   // "tiny" (32x24) or "scene" (320x240)
    parameter [16:0] EDGES = 169;
    parameter INIT = "vectors/tiny_gray.hex"; // frame buffer A contents             // golden Sobel-X edge count (from expected_numbers.txt)
    localparam NPIX = W * H;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg btn_run = 0; reg [1:0] sw_op = 0; reg [1:0] sw_k = 0;
    wire [1:0] op; wire [1:0] kernel; wire hist_pass, start, alert, busy, done_flag;
    wire [2:0] state; wire pass_done; wire [16:0] edge_count;

    control_fsm #(.DENSITY_LIMIT(EDGES - 1)) fsm (
        .clk(clk), .rst(rst), .rx_active(1'b0), .rx_done(1'b0), .btn_run(btn_run),
        .sw_op(sw_op), .sw_kernel(sw_k), .pass_done(pass_done), .edge_count(edge_count),
        .edge_kernel(abs_en), .op(op), .kernel(kernel), .hist_pass(hist_pass), .start(start), .alert(alert),
        .busy(busy), .done_flag(done_flag), .state(state));

    wire [71:0] coeff; wire [3:0] shift; wire abs_en;
    kernel_table kt (.sel(kernel), .coeff(coeff), .shift(shift), .abs_en(abs_en));

    wire [16:0] a_addr, b_addr; wire [7:0] a_data, b_data; wire b_we;
    proc_pipeline #(.W(W), .H(H), .VARIANT(VARIANT)) pp (
        .clk(clk), .rst(rst), .start(start), .op(op), .hist_pass(hist_pass),
        .coeff(coeff), .shift(shift), .abs_en(abs_en), .bin_thr(8'd128), .edge_thr(8'd128),
        .a_addr(a_addr), .a_data(a_data), .b_we(b_we), .b_addr(b_addr), .b_data(b_data),
        .done(pass_done), .edge_count(edge_count));

    wire [7:0] ua, ub, b_out; reg [16:0] chk = 0;
    bram_tdp #(.DEPTH(NPIX), .INIT_FILE(INIT))
        fba (clk, 1'b0, a_addr, 8'd0, a_data, 1'b0, 17'd0, 8'd0, ua);
    bram_tdp #(.DEPTH(NPIX)) fbb (clk, b_we, b_addr, b_data, ub, 1'b0, chk, 8'd0, b_out);

    reg [7:0] gold [0:NPIX-1];
    integer i, e, total = 0;

    task run_and_check(input [1:0] o, input [1:0] k, input [8*40-1:0] file, input [8*20-1:0] name);
        begin
            $readmemh(file, gold);
            @(negedge clk); sw_op = o; sw_k = k; btn_run = 1; @(negedge clk); btn_run = 0;
            @(negedge clk); wait (done_flag); repeat (3) @(negedge clk);
            e = 0;
            for (i = 0; i < NPIX; i = i + 1) begin
                chk = i; @(posedge clk); #1;
                if (b_out !== gold[i]) begin
                    if (e < 3) $display("    pixel %0d: got %0d expected %0d", i, b_out, gold[i]);
                    e = e + 1;
                end
            end
            $display("  %0s: %0s", name, e ? "FAIL" : "ok");
            total = total + e;
        end
    endtask

    initial begin
        repeat (3) @(posedge clk); rst = 0;
        if (IMG == "tiny") begin
            run_and_check(2'd3, 2'd0, "vectors/tiny_gray.hex",     "copy");
            run_and_check(2'd1, 2'd0, "vectors/bin_tiny_t128.hex", "binarize t=128");
            run_and_check(2'd2, 2'd0, "vectors/hist_tiny.hex",     "histogram EQ");
            run_and_check(2'd0, 2'd2, "vectors/conv_tiny_k2.hex",  "conv gaussian");
            if (alert !== 1'b0) begin $display("  alert should be off after Gaussian"); total = total + 1; end
            run_and_check(2'd0, 2'd0, "vectors/conv_tiny_k0.hex",  "conv sobel_x");
        end else begin
            run_and_check(2'd1, 2'd0, "vectors/bin_scene_t128.hex", "binarize t=128");
            run_and_check(2'd2, 2'd0, "vectors/hist_scene.hex",     "histogram EQ");
            run_and_check(2'd0, 2'd0, "vectors/conv_scene_k0.hex",  "conv sobel_x");
        end
        if (edge_count !== EDGES) begin $display("  edge count %0d expected %0d", edge_count, EDGES); total = total + 1; end
        else $display("  edge count %0d matches", edge_count);
        if (alert !== 1'b1) begin $display("  alert should be on after Sobel"); total = total + 1; end
        else $display("  alert raised correctly");
        if (total == 0) $display("PASS tb_proc %0s VARIANT=%0d", IMG, VARIANT);
        else            $display("FAIL tb_proc: %0d errors", total);
        $finish;
    end
endmodule
