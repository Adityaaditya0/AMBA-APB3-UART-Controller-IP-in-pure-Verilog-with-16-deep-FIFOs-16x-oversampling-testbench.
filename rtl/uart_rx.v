// ============================================================================
// Module:  uart_rx
// Project: AMBA APB3 UART Controller IP
// Description:
//   UART receiver with 16x oversampling and 3-sample majority voting for
//   noise immunity. Implements 2-FF metastability synchronizer, start-bit
//   validation, LSB-first data capture, framing error detection (invalid
//   stop bit), and overrun error detection (RX FIFO full on byte arrival).
//
// Author:  Aditya
// License: MIT
// ============================================================================

module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx_en,
    input  wire       tick_16x,
    input  wire       rx_in,
    input  wire       rx_fifo_full,
    output reg        rx_fifo_wr_en,
    output reg  [7:0] rx_fifo_wr_data,
    output reg        framing_err,
    output reg        overrun_err
);

    localparam [1:0] RX_IDLE  = 2'd0,
                     RX_START = 2'd1,
                     RX_DATA  = 2'd2,
                     RX_STOP  = 2'd3;

    reg [1:0] state, next_state;
    reg       rx_sync1, rx_sync2;
    reg [2:0] bit_idx;
    reg [3:0] tick_cnt;
    reg [7:0] shift_reg;
    reg [2:0] s_bits;

    wire voted_bits;
    assign voted_bits = (s_bits[0] & s_bits[1]) |
                        (s_bits[0] & s_bits[2]) |
                        (s_bits[1] & s_bits[2]);

    // 2 Flip-Flop Metastability Synchronizer
    always @(posedge clk) begin
        if (!rst_n) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
        end else begin
            rx_sync1 <= rx_in;
            rx_sync2 <= rx_sync1;
        end
    end

    // Combinational Next-State Logic
    always @(*) begin
        next_state = state;
        case (state)
            RX_IDLE: begin
                if (rx_en && rx_sync2 == 1'b0)
                    next_state = RX_START;
            end
            RX_START: begin
                if (tick_16x && (tick_cnt == 4'd10)) begin
                    if (voted_bits == 1'b0)
                        next_state = RX_DATA;
                    else
                        next_state = RX_IDLE;
                end
            end
            RX_DATA: begin
                if (tick_16x && (tick_cnt == 4'd15) && (bit_idx == 3'd7))
                    next_state = RX_STOP;
            end
            RX_STOP: begin
                if (tick_16x && (tick_cnt == 4'd10))
                    next_state = RX_IDLE;
            end
            default:
                next_state = RX_IDLE;
        endcase
    end

    // Sequential Datapath
    always @(posedge clk) begin
        if (!rst_n) begin
            state           <= RX_IDLE;
            tick_cnt        <= 4'd0;
            bit_idx         <= 3'd0;
            s_bits          <= 3'b111;
            shift_reg       <= 8'd0;
            rx_fifo_wr_en   <= 1'b0;
            rx_fifo_wr_data <= 8'd0;
            framing_err     <= 1'b0;
            overrun_err     <= 1'b0;
        end else begin
            state         <= next_state;
            rx_fifo_wr_en <= 1'b0;
            framing_err   <= 1'b0;
            overrun_err   <= 1'b0;

            case (state)
                RX_IDLE: begin
                    tick_cnt <= 4'd0;
                    bit_idx  <= 3'd0;
                    s_bits   <= 3'b111;
                end

                RX_START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) s_bits[0] <= rx_sync2;
                        if (tick_cnt == 4'd8) s_bits[1] <= rx_sync2;
                        if (tick_cnt == 4'd9) s_bits[2] <= rx_sync2;
                        if (tick_cnt == 4'd10)
                            tick_cnt <= 4'd0;
                        else
                            tick_cnt <= tick_cnt + 4'd1;
                    end
                end

                RX_DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) s_bits[0] <= rx_sync2;
                        if (tick_cnt == 4'd8) s_bits[1] <= rx_sync2;
                        if (tick_cnt == 4'd9) s_bits[2] <= rx_sync2;

                        if (tick_cnt == 4'd10) begin
                            // Shift in LSB-first from MSB side
                            shift_reg <= {voted_bits, shift_reg[7:1]};
                        end

                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            if (bit_idx == 3'd7)
                                bit_idx <= 3'd0;
                            else
                                bit_idx <= bit_idx + 3'd1;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                RX_STOP: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) s_bits[0] <= rx_sync2;
                        if (tick_cnt == 4'd8) s_bits[1] <= rx_sync2;
                        if (tick_cnt == 4'd9) s_bits[2] <= rx_sync2;

                        if (tick_cnt == 4'd10) begin
                            tick_cnt <= 4'd0;
                            if (voted_bits == 1'b0) begin
                                framing_err <= 1'b1;        // Missing stop bit
                            end else if (rx_fifo_full) begin
                                overrun_err <= 1'b1;        // RX FIFO full
                            end else begin
                                rx_fifo_wr_data <= shift_reg;
                                rx_fifo_wr_en   <= 1'b1;    // Push valid byte
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                default: tick_cnt <= 4'd0;
            endcase
        end
    end

endmodule
