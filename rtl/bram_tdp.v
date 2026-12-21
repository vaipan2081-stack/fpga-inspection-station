// =====================================================================
// bram_tdp.v                                OWNER: team (memory)
// ---------------------------------------------------------------------
// WHAT IT DOES : a memory with two independent ports (A and B).  Used
//                for frame buffer A (input image) and B (output image).
// EACH PORT    : we (write enable), addr, din (data in), dout (data out)
//
// Written in the exact pattern that Vivado turns into Block RAM:
// the read is REGISTERED, so data comes out one clock AFTER the address.
// (If dout were assigned directly from mem, Vivado could not use BRAM
//  and would need 614,400 flip-flops, which do not fit on the chip.)
//
// INIT_FILE: optional hex file loaded when the FPGA starts, so the
// monitor shows a picture before any image is sent.
// =====================================================================
`default_nettype none
module bram_tdp #(
    parameter DEPTH     = 320*240,
    parameter AW        = 17,           // address bits (2^17 > 76,800)
    parameter DW        = 8,            // data bits
    parameter INIT_FILE = ""
)(
    input  wire          clk,
    // port A
    input  wire          we_a,
    input  wire [AW-1:0] addr_a,
    input  wire [DW-1:0] din_a,
    output reg  [DW-1:0] dout_a,
    // port B
    input  wire          we_b,
    input  wire [AW-1:0] addr_b,
    input  wire [DW-1:0] din_b,
    output reg  [DW-1:0] dout_b
);
    (* ram_style = "block" *)
    reg [DW-1:0] mem [0:DEPTH-1];

    // load the start-up picture (Xilinx BRAM is all zeros otherwise)
    generate
        if (INIT_FILE != "") begin : load_picture
            initial $readmemh(INIT_FILE, mem);
        end
    endgenerate

    always @(posedge clk) begin           // port A
        if (we_a) mem[addr_a] <= din_a;
        dout_a <= mem[addr_a];
    end

    always @(posedge clk) begin           // port B
        if (we_b) mem[addr_b] <= din_b;
        dout_b <= mem[addr_b];
    end
endmodule
`default_nettype wire
