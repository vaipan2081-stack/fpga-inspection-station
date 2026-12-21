// =====================================================================
// tb_inspect.v - checks the INSPECTION STATION in the real RTL.
// ---------------------------------------------------------------------
// For every test board (python/inspection_demo.py --export writes them):
//   1. load its grey image into frame buffer A,
//   2. run Sobel X through control_fsm + proc_pipeline, then Sobel Y,
//   3. compare, with the Python model:
//        - the strong-edge COUNT (must match exactly),
//        - the verdict: alert (FAIL light) and reason (1 too few, 2 too many).
// The golden window is read from vectors/pcb_window.vh, so the same numbers
// that go into the FPGA are the ones tested here.
// Manifest line per board: countX countY alertX reasonX alertY reasonY
// =====================================================================
`timescale 1ns/1ps
`include "vectors/pcb_window.vh"
module tb_inspect;
    parameter W = 320, H = 240, VARIANT = 1;
    localparam NPIX = W * H;
    localparam NB   = `PCB_COUNT;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg btn_run = 0; reg [1:0] sw_op = 0, sw_k = 0;
    wire [1:0] op, kernel, reason;
    wire hist_pass, start, alert, busy, done_flag, pass_done;
    wire [2:0] state; wire [16:0] edge_count;
    wire [71:0] coeff; wire [3:0] shift; wire abs_en;

    control_fsm #(.DENSITY_LIMIT(`WIN_MAX_X), .DENSITY_MIN(`WIN_MIN_X),
                  .DENSITY_LIMIT_Y(`WIN_MAX_Y), .DENSITY_MIN_Y(`WIN_MIN_Y)) fsm (
        .clk(clk), .rst(rst), .rx_active(1'b0), .rx_done(1'b0), .btn_run(btn_run),
        .sw_op(sw_op), .sw_kernel(sw_k), .pass_done(pass_done), .edge_count(edge_count),
        .edge_kernel(abs_en), .op(op), .kernel(kernel), .hist_pass(hist_pass), .start(start),
        .alert(alert), .reason(reason), .busy(busy), .done_flag(done_flag), .state(state));

    kernel_table kt (.sel(kernel), .coeff(coeff), .shift(shift), .abs_en(abs_en));

    wire [16:0] a_addr, b_addr; wire [7:0] a_data, b_data; wire b_we;
    proc_pipeline #(.W(W), .H(H), .VARIANT(VARIANT)) pp (
        .clk(clk), .rst(rst), .start(start), .op(op), .hist_pass(hist_pass),
        .coeff(coeff), .shift(shift), .abs_en(abs_en), .bin_thr(8'd128), .edge_thr(8'd128),
        .a_addr(a_addr), .a_data(a_data), .b_we(b_we), .b_addr(b_addr), .b_data(b_data),
        .done(pass_done), .edge_count(edge_count));

    wire [7:0] ua, ub;
    bram_tdp #(.DEPTH(NPIX)) fba (clk, 1'b0, a_addr, 8'd0, a_data, 1'b0, 17'd0, 8'd0, ua);
    bram_tdp #(.DEPTH(NPIX)) fbb (clk, b_we, b_addr, b_data, ub, 1'b0, 17'd0, 8'd0, );

    reg [19:0] man [0:6*NB-1];
    integer n, errors = 0, checks = 0, fails_seen = 0;
    reg [8*24-1:0] fname;

    task run_pass(input [1:0] k);
        begin
            @(negedge clk); sw_op = 2'd0; sw_k = k; btn_run = 1;
            @(negedge clk); btn_run = 0;
            @(negedge clk); wait (done_flag); repeat (3) @(negedge clk);
        end
    endtask

    task check(input integer board, input [8*7-1:0] axis, input [16:0] exp_cnt,
               input exp_alert, input [1:0] exp_reason);
        begin
            checks = checks + 1;
            if (edge_count !== exp_cnt || alert !== exp_alert || reason !== exp_reason) begin
                errors = errors + 1;
                $display("  board %0d %0s: count %0d (exp %0d)  alert %b (exp %b)  reason %0d (exp %0d)",
                         board, axis, edge_count, exp_cnt, alert, exp_alert, reason, exp_reason);
            end
            if (alert) fails_seen = fails_seen + 1;
        end
    endtask

    initial begin
        $readmemh("vectors/pcb_manifest.hex", man);
        repeat (3) @(posedge clk); rst = 0;
        for (n = 0; n < NB; n = n + 1) begin
            $sformat(fname, "vectors/pcb_%0d.hex", n);
            $readmemh(fname, fba.mem);                       // put this board in frame buffer A
            run_pass(2'd0);                                  // Sobel X
            check(n, "Sobel X", man[6*n+0], man[6*n+2][0], man[6*n+3][1:0]);
            run_pass(2'd1);                                  // Sobel Y
            check(n, "Sobel Y", man[6*n+1], man[6*n+4][0], man[6*n+5][1:0]);
        end
        if (errors == 0)
            $display("PASS tb_inspect VARIANT=%0d: %0d boards, %0d runs, counts and verdicts match the Python model (%0d FAIL verdicts raised)",
                     VARIANT, NB, checks, fails_seen);
        else
            $display("FAIL tb_inspect: %0d of %0d checks wrong", errors, checks);
        $finish;
    end

    initial begin #2_000_000_000; $display("FAIL tb_inspect: timeout"); $finish; end
endmodule
