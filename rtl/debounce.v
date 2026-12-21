// =====================================================================
// debounce.v                          OWNER: team (board, buttons)
// ---------------------------------------------------------------------
// WHAT IT DOES : cleans up a push button.
// INPUT        : btn   - the raw button pin
// OUTPUTS      : level - the clean button state (1 = held down)
//                press - 1 for one clock each time it is pressed
//
// A real button "bounces": for a few milliseconds after a press it flips
// between 0 and 1 many times.  We only accept a new value after it has
// stayed the same for STABLE clock cycles (10 ms).
// =====================================================================
`default_nettype none
module debounce #(
    parameter STABLE = 1_000_000          // 10 ms at 100 MHz
)(
    input  wire clk,
    input  wire btn,
    output reg  level,
    output reg  press
);
    // 2-flip-flop synchronizer: the button is not timed to our clock
    reg btn_meta = 0, btn_safe = 0;
    reg [$clog2(STABLE+1)-1:0] same_for = 0;    // how long it has been different
    initial level = 1'b0;

    always @(posedge clk) begin
        btn_meta <= btn;
        btn_safe <= btn_meta;
        press    <= 1'b0;
        if (btn_safe == level)
            same_for <= 0;                       // nothing changed
        else if (same_for == STABLE - 1) begin   // changed and stayed changed for 10 ms
            same_for <= 0;
            level    <= btn_safe;
            if (btn_safe) press <= 1'b1;         // it was a press (0 -> 1)
        end else
            same_for <= same_for + 1'b1;
    end
endmodule
`default_nettype wire
