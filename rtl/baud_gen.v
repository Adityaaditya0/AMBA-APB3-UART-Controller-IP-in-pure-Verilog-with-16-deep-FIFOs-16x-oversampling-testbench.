// ============================================================================
// Module:  baud_gen
// Project: AMBA APB3 UART Controller IP
// Description:
//   Programmable baud rate generator producing a 16x oversampling tick.
//   Divides pclk by (baud_div) to generate tick_16x. With pclk = 50 MHz
//   and baud_div = 27, effective baud ≈ 50e6 / (27 × 16) ≈ 115741 (≈115200).
//
// Author:  Aditya
// License: MIT
// ============================================================================

module baud_gen #(
    parameter DIV_WIDTH = 16
)(
    input                      clk,
    input                      rst_n,
    input                      uart_en,
    input  [DIV_WIDTH-1:0]     baud_div,
    output reg                 tick_16x
);

    reg [DIV_WIDTH-1:0] count;

    localparam [DIV_WIDTH-1:0] ZERO = {DIV_WIDTH{1'b0}};
    localparam [DIV_WIDTH-1:0] ONE  = {{(DIV_WIDTH-1){1'b0}}, 1'b1};

    always @(posedge clk) begin
        if (!rst_n || !uart_en || (baud_div == ZERO)) begin
            count    <= ZERO;
            tick_16x <= 1'b0;
        end else if (count >= (baud_div - ONE)) begin
            count    <= ZERO;
            tick_16x <= 1'b1;
        end else begin
            count    <= count + ONE;
            tick_16x <= 1'b0;
        end
    end

endmodule
