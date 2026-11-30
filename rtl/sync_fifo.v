// ============================================================================
// Module:  sync_fifo
// Project: AMBA APB3 UART Controller IP
// Description:
//   Parameterizable synchronous First-Word Fall-Through (FWFT) FIFO.
//   Used for both TX and RX data buffering. Circular buffer with
//   read/write pointer management and full/empty status flags.
//
// Author:  Aditya
// License: MIT
// ============================================================================

module sync_fifo #(
    parameter DEPTH = 16,
    parameter WIDTH = 8
)(
    input                  clk,
    input                  rst,
    input                  wr_en,
    input  [WIDTH-1:0]     wr_data,
    input                  rd_en,
    output [WIDTH-1:0]     rd_data,
    output                 full,
    output                 empty
);

    localparam ADDR_WIDTH = $clog2(DEPTH);

    reg [WIDTH-1:0]      mem [0:DEPTH-1];
    reg [ADDR_WIDTH-1:0] wr_ptr;
    reg [ADDR_WIDTH-1:0] rd_ptr;
    reg [ADDR_WIDTH:0]   count;

    wire rd_valid;
    wire wr_valid;

    assign full    = (count == DEPTH);
    assign empty   = (count == 0);
    assign rd_data = mem[rd_ptr];
    assign rd_valid = rd_en && !empty;
    assign wr_valid = wr_en && !full;

    always @(posedge clk) begin
        if (!rst) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
            count  <= 0;
        end else begin
            if (wr_valid) begin
                mem[wr_ptr] <= wr_data;
                wr_ptr <= (wr_ptr == DEPTH-1) ? 0 : wr_ptr + 1;
            end
            if (rd_valid) begin
                rd_ptr <= (rd_ptr == DEPTH-1) ? 0 : rd_ptr + 1;
            end
            case ({wr_valid, rd_valid})
                2'b10:   count <= count + 1;
                2'b01:   count <= count - 1;
                default: count <= count;
            endcase
        end
    end

endmodule
