// ============================================================================
// Module:  uart_apb_top
// Project: AMBA APB3 UART Controller IP
// Description:
//   Top-level integration of an AMBA APB3 slave UART controller featuring
//   programmable baud rate (16x oversampling), 16-deep synchronous TX/RX
//   FIFOs, internal loopback mode, and level-sensitive RX interrupt.
//
// Author:  Aditya
// License: MIT
// ============================================================================

module uart_apb_top #(
    parameter FIFO_DEPTH = 16
)(
    // AMBA APB3 Slave Bus Interface
    input  wire        pclk,
    input  wire        presetn,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [3:0]  paddr,
    input  wire [31:0] pwdata,
    output wire [31:0] prdata,
    output wire        pready,
    output wire        irq,

    // External Serial UART Pins
    input  wire        rx,
    output wire        tx
);

    // ---------------------------------------------------------
    // Internal Interconnect Wires
    // ---------------------------------------------------------
    wire        tick_16x;
    wire [4:0]  ctrl_reg;
    wire [15:0] baud_div;

    // TX FIFO Wires
    wire        tx_fifo_wr_en;
    wire [7:0]  tx_fifo_wr_data;
    wire        tx_fifo_rd_en;
    wire [7:0]  tx_fifo_rd_data;
    wire        tx_fifo_full;
    wire        tx_fifo_empty;

    // RX FIFO Wires
    wire        rx_fifo_wr_en;
    wire [7:0]  rx_fifo_wr_data;
    wire        rx_fifo_rd_en;
    wire [7:0]  rx_fifo_rd_data;
    wire        rx_fifo_full;
    wire        rx_fifo_empty;

    // Transmitter & Receiver Status/Error Wires
    wire        tx_busy;
    wire        framing_err;
    wire        overrun_err;
    wire        rx_in;

    // Internal Loopback Mux (CTRL_REG[4] = loopback_en)
    assign rx_in = ctrl_reg[4] ? tx : rx;

    // ---------------------------------------------------------
    // 1. APB3 Slave Bus & Register Bank
    // ---------------------------------------------------------
    apb_reg_if u_apb_reg_if (
        .pclk            (pclk),
        .presetn         (presetn),
        .psel            (psel),
        .penable         (penable),
        .pwrite          (pwrite),
        .paddr           (paddr),
        .pwdata          (pwdata),
        .prdata          (prdata),
        .pready          (pready),
        .irq             (irq),

        .tx_fifo_wr_en   (tx_fifo_wr_en),
        .tx_fifo_wr_data (tx_fifo_wr_data),
        .tx_fifo_full    (tx_fifo_full),
        .tx_fifo_empty   (tx_fifo_empty),

        .rx_fifo_rd_en   (rx_fifo_rd_en),
        .rx_fifo_rd_data (rx_fifo_rd_data),
        .rx_fifo_full    (rx_fifo_full),
        .rx_fifo_empty   (rx_fifo_empty),

        .tx_busy         (tx_busy),
        .framing_err     (framing_err),
        .overrun_err     (overrun_err),
        .ctrl_reg        (ctrl_reg),
        .baud_div        (baud_div)
    );

    // ---------------------------------------------------------
    // 2. Programmable 16x Oversampling Baud Rate Generator
    // ---------------------------------------------------------
    baud_gen u_baud_gen (
        .clk      (pclk),
        .rst_n    (presetn),
        .uart_en  (ctrl_reg[0]),
        .baud_div (baud_div),
        .tick_16x (tick_16x)
    );

    // ---------------------------------------------------------
    // 3. Transmit (TX) Synchronous FWFT FIFO
    // ---------------------------------------------------------
    sync_fifo #(
        .DEPTH (FIFO_DEPTH),
        .WIDTH (8)
    ) u_tx_fifo (
        .clk     (pclk),
        .rst     (presetn),
        .wr_en   (tx_fifo_wr_en),
        .wr_data (tx_fifo_wr_data),
        .rd_en   (tx_fifo_rd_en),
        .rd_data (tx_fifo_rd_data),
        .full    (tx_fifo_full),
        .empty   (tx_fifo_empty)
    );

    // ---------------------------------------------------------
    // 4. UART Transmitter (Parallel-to-Serial)
    // ---------------------------------------------------------
    uart_tx u_uart_tx (
        .clk             (pclk),
        .rst_n           (presetn),
        .tx_en           (ctrl_reg[1]),
        .tick_16x        (tick_16x),
        .tx_fifo_empty   (tx_fifo_empty),
        .tx_fifo_rd_data (tx_fifo_rd_data),
        .tx_fifo_rd_en   (tx_fifo_rd_en),
        .tx_busy         (tx_busy),
        .tx              (tx)
    );

    // ---------------------------------------------------------
    // 5. UART Receiver (Serial-to-Parallel + Majority Voter)
    // ---------------------------------------------------------
    uart_rx u_uart_rx (
        .clk             (pclk),
        .rst_n           (presetn),
        .rx_en           (ctrl_reg[2]),
        .tick_16x        (tick_16x),
        .rx_in           (rx_in),
        .rx_fifo_full    (rx_fifo_full),
        .rx_fifo_wr_en   (rx_fifo_wr_en),
        .rx_fifo_wr_data (rx_fifo_wr_data),
        .framing_err     (framing_err),
        .overrun_err     (overrun_err)
    );

    // ---------------------------------------------------------
    // 6. Receive (RX) Synchronous FWFT FIFO
    // ---------------------------------------------------------
    sync_fifo #(
        .DEPTH (FIFO_DEPTH),
        .WIDTH (8)
    ) u_rx_fifo (
        .clk     (pclk),
        .rst     (presetn),
        .wr_en   (rx_fifo_wr_en),
        .wr_data (rx_fifo_wr_data),
        .rd_en   (rx_fifo_rd_en),
        .rd_data (rx_fifo_rd_data),
        .full    (rx_fifo_full),
        .empty   (rx_fifo_empty)
    );

endmodule
