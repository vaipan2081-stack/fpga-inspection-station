// =====================================================================
// control_fsm.v                     OWNER: team (control, FSM)
// ---------------------------------------------------------------------
// WHAT IT DOES : the "brain".  Decides WHEN to process, FREEZES the
//                switch settings for that run, and makes the DECISION
//                that drives the alert LED.
// INPUTS       : rx_active, rx_done - an image is arriving / has arrived
//                btn_run            - RUN button (or the power-up auto run)
//                sw_op, sw_kernel   - switch settings
//                pass_done          - the processing pass has finished
//                edge_count         - strong-edge pixels counted in the pass
//                edge_kernel        - 1 if the filter is Sobel X or Sobel Y
// OUTPUTS      : op, kernel         - the frozen settings for this run
//                hist_pass          - histogram: 0 = counting pass, 1 = mapping pass
//                start              - 1 for one clock: start a pass
//                alert              - LED 7
//                busy, done_flag, state - shown on the LEDs
//
// STATES (the machine is always in exactly one):
//   IDLE   --image starts arriving-->              RX
//   RX     --whole image received-->               START
//   IDLE   --RUN button-->                         START
//   START  --freeze switches, start pass 1-->      WAIT1
//   WAIT1  --pass done, operation is histogram-->  start pass 2, WAIT2
//   WAIT1  --pass done, anything else-->           DECIDE
//   WAIT2  --pass done-->                          DECIDE
//   DECIDE --set the alert LED-->                  IDLE
//
// THE DECISION (inspection window): after an edge filter (Sobel X or Y)
// the strong-edge count is compared with a GOLDEN WINDOW learned from a
// known-good part:
//        count < DENSITY_MIN   -> FAIL, reason 1 "too few edges"
//                                 (missing component, blank label)
//        count > DENSITY_LIMIT -> FAIL, reason 2 "too many edges"
//                                 (crack, scratch, solder bridge, debris)
//        otherwise             -> PASS, reason 0
// The alert LED (LED 7) is the FAIL light.  Sobel X uses DENSITY_MIN /
// DENSITY_LIMIT, Sobel Y uses DENSITY_MIN_Y / DENSITY_LIMIT_Y, because
// the two filters count different numbers of edge pixels on the same part.
// After any other filter the alert turns OFF (a bright pixel after a blur
// is not an "edge").
//
// BACKWARD COMPATIBLE: with the defaults (MIN = 0, Y = X) the machine
// behaves exactly like the original "more than DENSITY_LIMIT" alert.
// =====================================================================
`default_nettype none
module control_fsm #(
    parameter [16:0] DENSITY_LIMIT   = 17'd2400,       // Sobel X: max edge pixels
    parameter [16:0] DENSITY_MIN     = 17'd0,          // Sobel X: min edge pixels (0 = off)
    parameter [16:0] DENSITY_LIMIT_Y = DENSITY_LIMIT,  // Sobel Y: max edge pixels
    parameter [16:0] DENSITY_MIN_Y   = DENSITY_MIN     // Sobel Y: min edge pixels
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        rx_active,
    input  wire        rx_done,
    input  wire        btn_run,
    input  wire [1:0]  sw_op,
    input  wire [1:0]  sw_kernel,
    input  wire        pass_done,
    input  wire [16:0] edge_count,
    input  wire        edge_kernel,
    output reg  [1:0]  op,
    output reg  [1:0]  kernel,
    output reg         hist_pass,
    output reg         start,
    output reg         alert,       // FAIL light (LED 7)
    output reg  [1:0]  reason,      // 0 pass / not an edge run, 1 too few edges, 2 too many
    output reg         busy,
    output reg         done_flag,
    output reg  [2:0]  state
);
    localparam IDLE = 3'd0, RX = 3'd1, START = 3'd2, WAIT1 = 3'd3, WAIT2 = 3'd4, DECIDE = 3'd5;
    localparam OP_CONV = 2'd0, OP_HIST = 2'd2;

    always @(posedge clk) begin
        start <= 1'b0;                          // start is a one-clock pulse
        if (rst) begin
            state     <= IDLE;
            alert     <= 1'b0;
            reason    <= 2'd0;
            busy      <= 1'b0;
            done_flag <= 1'b0;
            op        <= 0;
            kernel    <= 0;
            hist_pass <= 0;
        end else begin
            case (state)
            IDLE: begin
                busy <= 1'b0;
                if (rx_active) begin
                    state     <= RX;
                    done_flag <= 1'b0;
                end else if (btn_run)
                    state <= START;
            end
            RX: begin
                if (rx_done)         state <= START;
                else if (!rx_active) state <= IDLE;     // the image was abandoned
            end
            START: begin
                op        <= sw_op;                    // freeze the switch settings
                kernel    <= sw_kernel;
                hist_pass <= 1'b0;
                start     <= 1'b1;
                busy      <= 1'b1;
                done_flag <= 1'b0;
                state     <= WAIT1;
            end
            WAIT1: begin
                if (pass_done) begin
                    if (op == OP_HIST) begin           // histogram needs a second pass
                        hist_pass <= 1'b1;
                        start     <= 1'b1;
                        state     <= WAIT2;
                    end else
                        state <= DECIDE;
                end
            end
            WAIT2: begin
                if (pass_done) state <= DECIDE;
            end
            DECIDE: begin
                // inspection window: Sobel Y (kernel 1) has its own limits
                if (op == OP_CONV && edge_kernel) begin
                    if (edge_count < (kernel[0] ? DENSITY_MIN_Y : DENSITY_MIN)) begin
                        alert  <= 1'b1;
                        reason <= 2'd1;                 // too few edges
                    end else if (edge_count > (kernel[0] ? DENSITY_LIMIT_Y : DENSITY_LIMIT)) begin
                        alert  <= 1'b1;
                        reason <= 2'd2;                 // too many edges
                    end else begin
                        alert  <= 1'b0;
                        reason <= 2'd0;                 // inside the window: PASS
                    end
                end else begin
                    alert  <= 1'b0;                     // not an edge run: no verdict
                    reason <= 2'd0;
                end
                done_flag <= 1'b1;
                busy      <= 1'b0;
                state     <= IDLE;
            end
            default: state <= IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
