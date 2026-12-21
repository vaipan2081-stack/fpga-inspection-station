// =====================================================================
// tb_fsm.v - self-checking test of the inspection window in control_fsm
// ---------------------------------------------------------------------
// Drives the FSM directly (no image data).  For each case it:
//   1. sets the switches (operation + kernel) and the edge count,
//   2. presses RUN, answers pass_done like the pipeline would,
//   3. checks alert and reason after DECIDE.
// Window used: Sobel X 1000..3000, Sobel Y 500..1500.
// =====================================================================
`timescale 1ns/1ps
module tb_fsm;
    reg clk = 0, rst = 1;
    always #5 clk = ~clk;

    reg        btn_run = 0;
    reg  [1:0] sw_op = 0, sw_kernel = 0;
    reg        pass_done = 0;
    reg [16:0] edge_count = 0;
    reg        edge_kernel = 1;
    wire [1:0] op, kernel, reason;
    wire       hist_pass, start, alert, busy, done_flag;
    wire [2:0] state;

    control_fsm #(.DENSITY_LIMIT(17'd3000), .DENSITY_MIN(17'd1000),
                  .DENSITY_LIMIT_Y(17'd1500), .DENSITY_MIN_Y(17'd500)) dut (
        .clk(clk), .rst(rst), .rx_active(1'b0), .rx_done(1'b0), .btn_run(btn_run),
        .sw_op(sw_op), .sw_kernel(sw_kernel), .pass_done(pass_done),
        .edge_count(edge_count), .edge_kernel(edge_kernel),
        .op(op), .kernel(kernel), .hist_pass(hist_pass), .start(start),
        .alert(alert), .reason(reason), .busy(busy), .done_flag(done_flag), .state(state));

    integer errors = 0, cases = 0;

    // run one full pass and check the verdict
    task check(input [1:0] t_op, input [1:0] t_kernel, input kern_is_edge,
               input [16:0] cnt, input exp_alert, input [1:0] exp_reason);
        integer w;
        begin
            // inputs are driven on the FALLING edge so the FSM (rising edge)
            // always sees them stable - no race with the clock
            @(negedge clk);
            sw_op = t_op; sw_kernel = t_kernel; edge_kernel = kern_is_edge; edge_count = cnt;
            @(negedge clk); btn_run = 1; @(negedge clk); btn_run = 0;
            // wait until the FSM is in WAIT1 (state 3), then finish the pass(es)
            w = 0; while (state !== 3'd3 && w < 50) begin @(negedge clk); w = w + 1; end
            repeat (5) @(negedge clk);
            pass_done = 1; @(negedge clk); pass_done = 0;
            if (t_op == 2'd2) begin                 // histogram: second pass
                repeat (5) @(negedge clk);
                pass_done = 1; @(negedge clk); pass_done = 0;
            end
            // done_flag was cleared in START, so it only rises again in DECIDE
            w = 0; while (!done_flag && w < 50) begin @(negedge clk); w = w + 1; end
            @(negedge clk);
            cases = cases + 1;
            if (alert !== exp_alert || reason !== exp_reason) begin
                errors = errors + 1;
                $display("  MISMATCH op=%0d k=%0d count=%0d : alert=%b reason=%0d (expected %b / %0d)",
                         t_op, t_kernel, cnt, alert, reason, exp_alert, exp_reason);
            end
        end
    endtask

    initial begin
        repeat (4) @(posedge clk); rst = 0; repeat (2) @(posedge clk);

        // ---- Sobel X, window 1000..3000 ----
        check(0, 0, 1,    0, 1, 1);   // blank frame: too few
        check(0, 0, 1,  999, 1, 1);   // just under the minimum
        check(0, 0, 1, 1000, 0, 0);   // exactly the minimum: pass
        check(0, 0, 1, 2000, 0, 0);   // typical good part
        check(0, 0, 1, 3000, 0, 0);   // exactly the maximum: pass
        check(0, 0, 1, 3001, 1, 2);   // just over: too many
        check(0, 0, 1, 9000, 1, 2);   // very busy image
        // ---- Sobel Y uses its own window 500..1500 ----
        check(0, 1, 1,  499, 1, 1);
        check(0, 1, 1,  500, 0, 0);
        check(0, 1, 1, 1500, 0, 0);
        check(0, 1, 1, 1501, 1, 2);
        check(0, 1, 1, 2000, 1, 2);   // would PASS on X, must FAIL on Y
        // ---- no verdict for non-edge runs ----
        check(0, 2, 0,    0, 0, 0);   // Gaussian, count irrelevant
        check(0, 3, 0, 9000, 0, 0);   // sharpen
        check(1, 0, 1, 9000, 0, 0);   // threshold
        check(2, 0, 1,    0, 0, 0);   // histogram EQ (two passes)
        check(3, 0, 1, 9000, 0, 0);   // copy
        // ---- FAIL is cleared by a later good run ----
        check(0, 0, 1, 9000, 1, 2);
        check(0, 0, 1, 2000, 0, 0);

        if (errors == 0) $display("PASS tb_fsm: %0d inspection-window cases correct (X and Y windows, no verdict for non-edge runs)", cases);
        else             $display("FAIL tb_fsm: %0d of %0d cases wrong", errors, cases);
        $finish;
    end

    initial begin #5_000_000; $display("FAIL tb_fsm: timeout"); $finish; end
endmodule
