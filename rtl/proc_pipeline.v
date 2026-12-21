// =====================================================================
// proc_pipeline.v                   OWNER: team (processing)
// ---------------------------------------------------------------------
// WHAT IT DOES : runs ONE processing pass:
//   frame buffer A --frame_reader--> [the chosen filter] --frame_writer--> frame buffer B
//
// op (frozen by the FSM) chooses the filter:
//   0 = 3x3 convolution (Sobel X / Sobel Y / Gaussian / Sharpen)
//   1 = threshold
//   2 = histogram equalization (hist_pass 0 = count, 1 = map)
//   3 = copy (the plain gray picture)
//
// Only the chosen filter gets "valid" from the reader; the others get 0
// and do nothing.  The "ready" going back to the reader, and the pixels
// going to the writer, are taken from the chosen filter.
// =====================================================================
`default_nettype none
module proc_pipeline #(
    parameter W       = 320,
    parameter H       = 240,
    parameter VARIANT = 1,
    parameter AW      = 17
)(
    input  wire          clk,
    input  wire          rst,
    input  wire          start,
    input  wire [1:0]    op,
    input  wire          hist_pass,
    input  wire [71:0]   coeff,
    input  wire [3:0]    shift,
    input  wire          abs_en,
    input  wire [7:0]    bin_thr,
    input  wire [7:0]    edge_thr,
    // frame buffer A (read)
    output wire [AW-1:0] a_addr,
    input  wire [7:0]    a_data,
    // frame buffer B (write)
    output wire          b_we,
    output wire [AW-1:0] b_addr,
    output wire [7:0]    b_data,
    // status
    output reg           done,
    output wire [16:0]   edge_count
);
    localparam NPIX = W * H;
    localparam OP_CONV = 2'd0, OP_THRESH = 2'd1, OP_HIST = 2'd2, OP_COPY = 2'd3;

    wire is_conv   = (op == OP_CONV);
    wire is_thresh = (op == OP_THRESH);
    wire is_hist   = (op == OP_HIST);

    // ---- reader: frame buffer A -> pixel stream ----
    wire [7:0] r_data; wire r_valid, r_last, r_busy; reg r_ready;
    frame_reader #(.NPIX(NPIX), .AW(AW)) u_rd (
        .clk(clk), .rst(rst), .start(start), .rd_addr(a_addr), .rd_data(a_data),
        .m_data(r_data), .m_valid(r_valid), .m_ready(r_ready), .m_last(r_last), .busy(r_busy));

    // ---- the three filters ----
    wire c_ready, c_valid, c_last, c_done; wire [7:0] c_data;
    conv_engine #(.W(W), .H(H), .VARIANT(VARIANT)) u_conv (
        .clk(clk), .rst(rst), .start(start && is_conv),
        .coeff(coeff), .shift(shift), .abs_en(abs_en),
        .s_data(r_data), .s_valid(r_valid && is_conv), .s_ready(c_ready),
        .m_data(c_data), .m_valid(c_valid), .m_last(c_last), .m_ready(1'b1), .done(c_done));

    wire t_ready, t_valid, t_last; wire [7:0] t_data;
    binarize u_thresh (
        .clk(clk), .rst(rst), .thr(bin_thr),
        .s_data(r_data), .s_valid(r_valid && is_thresh), .s_last(r_last), .s_ready(t_ready),
        .m_data(t_data), .m_valid(t_valid), .m_last(t_last), .m_ready(1'b1));

    wire h_ready, h_valid, h_last, h_lut_ready, h_table_done; wire [7:0] h_data;
    hist_eq #(.NPIX(NPIX)) u_hist (
        .clk(clk), .rst(rst), .start_count(start && is_hist && !hist_pass),
        .lut_ready(h_lut_ready), .table_done(h_table_done), .map_mode(is_hist && hist_pass),
        .s_data(r_data), .s_valid(r_valid && is_hist), .s_last(r_last), .s_ready(h_ready),
        .m_data(h_data), .m_valid(h_valid), .m_last(h_last), .m_ready(1'b1));

    // ---- pick the chosen filter's signals ----
    reg [7:0] out_data; reg out_valid;
    always @(*) begin
        case (op)
        OP_CONV:   begin r_ready = c_ready; out_data = c_data; out_valid = c_valid; end
        OP_THRESH: begin r_ready = t_ready; out_data = t_data; out_valid = t_valid; end
        OP_HIST:   begin r_ready = h_ready; out_data = h_data; out_valid = h_valid && hist_pass; end
        default:   begin r_ready = 1'b1;    out_data = r_data; out_valid = r_valid;  end  // copy
        endcase
    end

    // ---- writer: pixel stream -> frame buffer B ----
    wire w_done, w_ready;
    frame_writer #(.NPIX(NPIX), .AW(AW)) u_wr (
        .clk(clk), .rst(rst), .start(start), .s_data(out_data), .s_valid(out_valid), .s_ready(w_ready),
        .we(b_we), .wr_addr(b_addr), .wr_data(b_data), .done(w_done));

    // ---- count strong edges in the convolution output ----
    edge_density u_edge (.clk(clk), .clear(start), .thr(edge_thr),
        .data(c_data), .fire(c_valid && is_conv), .count(edge_count));

    // ---- the pass is done when... ----
    //   histogram counting pass: when the table is ready
    //   every other pass:        when the writer has written the last pixel
    wire counting_pass = is_hist && !hist_pass;
    always @(posedge clk)
        done <= !rst && (counting_pass ? h_table_done : w_done);
endmodule
`default_nettype wire
