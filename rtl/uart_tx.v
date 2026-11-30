// ============================================================================
// Module:  uart_tx
// Project: AMBA APB3 UART Controller IP
// Description:
//   UART transmitter serializer. Sends data from the TX FIFO as standard
//   UART frames: 1 start bit + 8 data bits (LSB first) + 1 stop bit.
//   Clocked at 16x baud rate tick for precise bit timing.
//
// Author:  Aditya
// License: MIT
// ============================================================================

module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_en,
    input  wire       tick_16x,
    input  wire       tx_fifo_empty,
    input  wire [7:0] tx_fifo_rd_data,
    output reg        tx_fifo_rd_en,
    output reg        tx_busy,
    output reg        tx
);

    localparam [1:0] TX_IDLE  = 2'd0,
                     TX_START = 2'd1,
                     TX_DATA  = 2'd2,
                     TX_STOP  = 2'd3;

    reg [1:0] state, next_state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_reg;

    // ---------------------------------------------------------
    // 1. Combinational Next-State Logic (Pure State Transitions)
    // ---------------------------------------------------------
    always @(*) begin
        next_state = state; // Default prevents latch inference

        case (state)
            TX_IDLE: begin
                if (tx_en && !tx_fifo_empty)
                    next_state = TX_START;
            end

            TX_START: begin
                if (tick_16x && (tick_cnt == 4'd15))
                    next_state = TX_DATA;
            end

            TX_DATA: begin
                if (tick_16x && (tick_cnt == 4'd15) && (bit_idx == 3'd7))
                    next_state = TX_STOP;
            end

            TX_STOP: begin
                if (tick_16x && (tick_cnt == 4'd15))
                    next_state = TX_IDLE;
            end

            default: next_state = TX_IDLE;
        endcase
    end

    // ---------------------------------------------------------
    // 2. Sequential State & Registered Datapath Block
    // ---------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            state         <= TX_IDLE;
            tick_cnt      <= 4'd0;
            bit_idx       <= 3'd0;
            shift_reg     <= 8'd0;
            tx_fifo_rd_en <= 1'b0;
            tx_busy       <= 1'b0;
            tx            <= 1'b1;
        end else begin
            state         <= next_state;
            tx_fifo_rd_en <= 1'b0; // Default single-cycle strobe

            case (state)
                TX_IDLE: begin
                    tx       <= 1'b1;
                    tick_cnt <= 4'd0;
                    bit_idx  <= 3'd0;

                    if (tx_en && !tx_fifo_empty) begin
                        shift_reg     <= tx_fifo_rd_data;
                        tx_fifo_rd_en <= 1'b1;
                        tx_busy       <= 1'b1;
                    end else begin
                        tx_busy       <= 1'b0;
                    end
                end

                TX_START: begin
                    tx <= 1'b0;
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15)
                            tick_cnt <= 4'd0;
                        else
                            tick_cnt <= tick_cnt + 4'd1;
                    end
                end

                TX_DATA: begin
                    tx <= shift_reg[0];
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            if (bit_idx == 3'd7) begin
                                bit_idx <= 3'd0;
                            end else begin
                                shift_reg <= {1'b0, shift_reg[7:1]};
                                bit_idx   <= bit_idx + 3'd1;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                TX_STOP: begin
                    tx <= 1'b1;
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15)
                            tick_cnt <= 4'd0;
                        else
                            tick_cnt <= tick_cnt + 4'd1;
                    end
                end

                default: begin
                    tx      <= 1'b1;
                    tx_busy <= 1'b0;
                end
            endcase
        end
    end

endmodule
