// ============================================================================
// Module:  apb_reg_if
// Project: AMBA APB3 UART Controller IP
// Description:
//   APB3 slave register interface providing DATA_REG (0x0), STAT_REG (0x4),
//   CTRL_REG (0x8), and BAUD_REG (0xC). Implements zero-wait-state APB3
//   transfers, sticky error flags with clear-on-read, and a level-sensitive
//   RX data available interrupt.
//
// Author:  Aditya
// License: MIT
// ============================================================================

module apb_reg_if (
    // APB3 Slave Bus Interface
    input  wire        pclk,
    input  wire        presetn,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [3:0]  paddr,
    input  wire [31:0] pwdata,
    output reg  [31:0] prdata,
    output wire        pready,
    output wire        irq,

    // FIFO & UART Datapath Connections
    output wire        tx_fifo_wr_en,
    output wire [7:0]  tx_fifo_wr_data,
    input  wire        tx_fifo_full,
    input  wire        tx_fifo_empty,

    output wire        rx_fifo_rd_en,
    input  wire [7:0]  rx_fifo_rd_data,
    input  wire        rx_fifo_full,
    input  wire        rx_fifo_empty,

    input  wire        tx_busy,
    input  wire        framing_err,
    input  wire        overrun_err,
    output reg  [4:0]  ctrl_reg,
    output reg  [15:0] baud_div
);

    reg framing_err_sticky;
    reg overrun_err_sticky;

    wire apb_wr;
    wire apb_rd;

    // Zero-wait-state APB3 slave
    assign pready = 1'b1;

    // Valid APB ACCESS phase strobes (assert for 1 cycle per transfer)
    assign apb_wr = psel && penable && pwrite;
    assign apb_rd = psel && penable && !pwrite;

    // Direct FIFO push/pop strobes on DATA_REG (0x0)
    assign tx_fifo_wr_en   = apb_wr && (paddr == 4'h0);
    assign tx_fifo_wr_data = pwdata[7:0];
    assign rx_fifo_rd_en   = apb_rd && (paddr == 4'h0);

    // Level-sensitive RX data available interrupt
    assign irq = ctrl_reg[3] && !rx_fifo_empty;

    // Configuration registers & sticky error flags
    always @(posedge pclk) begin
        if (!presetn) begin
            ctrl_reg           <= 5'd0;
            baud_div           <= 16'd27;   // Default: 115200 baud @ 50 MHz
            framing_err_sticky <= 1'b0;
            overrun_err_sticky <= 1'b0;
        end else begin
            // Write CTRL_REG (0x8) and BAUD_REG (0xC)
            if (apb_wr) begin
                case (paddr)
                    4'h8: ctrl_reg <= pwdata[4:0];
                    4'hC: baud_div <= pwdata[15:0];
                    default: ;
                endcase
            end

            // Sticky error latches (set on 1-cycle pulse, cleared on STATUS_REG read)
            if (framing_err)
                framing_err_sticky <= 1'b1;
            else if (apb_rd && (paddr == 4'h4))
                framing_err_sticky <= 1'b0;

            if (overrun_err)
                overrun_err_sticky <= 1'b1;
            else if (apb_rd && (paddr == 4'h4))
                overrun_err_sticky <= 1'b0;
        end
    end

    // Combinational APB read multiplexer (valid immediately during ACCESS phase)
    always @(*) begin
        prdata = 32'd0;
        case (paddr)
            4'h0: prdata = {24'd0, rx_fifo_rd_data};
            4'h4: prdata = {25'd0, overrun_err_sticky, framing_err_sticky,
                            tx_busy, rx_fifo_empty, rx_fifo_full,
                            tx_fifo_empty, tx_fifo_full};
            4'h8: prdata = {27'd0, ctrl_reg};
            4'hC: prdata = {16'd0, baud_div};
            default: prdata = 32'd0;
        endcase
    end

endmodule
