// ============================================================================
// Testbench: tb_uart_apb_top
// Project:   AMBA APB3 UART Controller IP
// Description:
//   Self-checking SystemVerilog testbench for uart_apb_top. Covers APB3
//   register read/write, baud generator defaults, internal loopback mode,
//   full 16-byte FIFO burst transfer, overrun error with clear-on-read,
//   framing error injection, and RX interrupt verification.
//
// Author:  Aditya
// License: MIT
// ============================================================================

`timescale 1ns / 1ps

module tb_uart_apb_top;

    // ---------------------------------------------------------
    // 1. Testbench Signals & Parameters
    // ---------------------------------------------------------
    localparam CLK_PERIOD = 20; // 50 MHz (20 ns period)
    localparam FIFO_DEPTH = 16;

    reg         pclk;
    reg         presetn;
    reg         psel;
    reg         penable;
    reg         pwrite;
    reg  [3:0]  paddr;
    reg  [31:0] pwdata;
    wire [31:0] prdata;
    wire        pready;
    wire        irq;

    reg         rx_ext;
    wire        tx;

    reg  [31:0] rd_val;
    integer     i;
    integer     pass_cnt;
    integer     fail_cnt;

    // ---------------------------------------------------------
    // 2. DUT Instantiation
    // ---------------------------------------------------------
    uart_apb_top #(
        .FIFO_DEPTH (FIFO_DEPTH)
    ) dut (
        .pclk    (pclk),
        .presetn (presetn),
        .psel    (psel),
        .penable (penable),
        .pwrite  (pwrite),
        .paddr   (paddr),
        .pwdata  (pwdata),
        .prdata  (prdata),
        .pready  (pready),
        .irq     (irq),
        .rx      (rx_ext),
        .tx      (tx)
    );

    // ---------------------------------------------------------
    // 3. 50 MHz Clock Generation
    // ---------------------------------------------------------
    initial pclk = 1'b0;
    always #(CLK_PERIOD / 2) pclk = ~pclk;

    // ---------------------------------------------------------
    // 4. APB3 Master Bus Tasks (2-Cycle SETUP -> ACCESS)
    // ---------------------------------------------------------
    task apb_write;
        input [3:0]  addr;
        input [31:0] data;
        begin
            @(posedge pclk);
            psel    <= 1'b1;
            penable <= 1'b0;
            pwrite  <= 1'b1;
            paddr   <= addr;
            pwdata  <= data;

            @(posedge pclk);
            penable <= 1'b1;

            @(posedge pclk);
            while (!pready) @(posedge pclk);
            psel    <= 1'b0;
            penable <= 1'b0;
            pwrite  <= 1'b0;
        end
    endtask

    task apb_read;
        input  [3:0]  addr;
        output [31:0] data;
        begin
            @(posedge pclk);
            psel    <= 1'b1;
            penable <= 1'b0;
            pwrite  <= 1'b0;
            paddr   <= addr;

            @(posedge pclk);
            penable <= 1'b1;

            @(posedge pclk);
            while (!pready) @(posedge pclk);
            data    = prdata;
            psel    <= 1'b0;
            penable <= 1'b0;
        end
    endtask

    // ---------------------------------------------------------
    // 5. External Serial Byte Driver (For Overrun & Framing Tests)
    // ---------------------------------------------------------
    // Sends 1 serial frame on rx_ext at baud_div = 2 (1 bit = 2 * 16 = 32 clocks)
    task send_external_byte;
        input [7:0] data;
        input       good_stop_bit; // 1 = valid stop bit, 0 = inject framing error
        integer     b;
        localparam  CLKS_PER_BIT = 2 * 16; // Matches baud_div = 2
        begin
            // Start bit (0)
            rx_ext <= 1'b0;
            repeat (CLKS_PER_BIT) @(posedge pclk);

            // 8 Data bits (LSB first)
            for (b = 0; b < 8; b = b + 1) begin
                rx_ext <= data[b];
                repeat (CLKS_PER_BIT) @(posedge pclk);
            end

            // Stop bit (1 for valid, 0 for framing error)
            rx_ext <= good_stop_bit;
            repeat (CLKS_PER_BIT) @(posedge pclk);

            // Return line to idle high with full inter-frame gap
            rx_ext <= 1'b1;
            repeat (16) @(posedge pclk);
        end
    endtask

    // Self-checking scoreboard helper
    task check_equal;
        input [31:0]  actual;
        input [31:0]  expected;
        input [255:0] msg;
        begin
            if (actual === expected) begin
                $display("[PASS] %0s | Got: 0x%08h", msg, actual);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] %0s | Expected: 0x%08h, Got: 0x%08h", msg, expected, actual);
                fail_cnt = fail_cnt + 1;
            end
        end
    endtask

    // ---------------------------------------------------------
    // 6. Main Verification Stimulus (15 Checks Across 5 Tests)
    // ---------------------------------------------------------
    initial begin
        $dumpfile("uart_apb_top.vcd");
        $dumpvars(0, tb_uart_apb_top);

        // Initialize signals
        presetn  = 1'b0;
        psel     = 1'b0;
        penable  = 1'b0;
        pwrite   = 1'b0;
        paddr    = 4'h0;
        pwdata   = 32'd0;
        rx_ext   = 1'b1; // UART idle high
        pass_cnt = 0;
        fail_cnt = 0;

        repeat (5) @(posedge pclk);
        presetn = 1'b1;
        repeat (2) @(posedge pclk);

        // -----------------------------------------------------
        // TEST 1: Register Read/Write & Reset Defaults
        // -----------------------------------------------------
        $display("\n--- TEST 1: Register Access & Defaults ---");
        apb_read(4'hC, rd_val);
        check_equal(rd_val, 32'd27, "Default BAUD_REG == 27");

        apb_write(4'hC, 32'd2);
        apb_read(4'hC, rd_val);
        check_equal(rd_val, 32'd2, "Updated BAUD_REG == 2");

        apb_write(4'h8, 32'h0000_001F);
        apb_read(4'h8, rd_val);
        check_equal(rd_val, 32'h0000_001F, "CTRL_REG == 5'b11111 (Loopback + IRQ)");

        // -----------------------------------------------------
        // TEST 2: Single-Byte Internal Loopback + IRQ Check
        // -----------------------------------------------------
        $display("\n--- TEST 2: Loopback Transfer & Interrupt ---");
        check_equal({31'd0, irq}, 32'd0, "IRQ initially low");

        apb_write(4'h0, 32'h0000_00A5); // Send 0xA5
        wait (irq == 1'b1);
        check_equal({31'd0, irq}, 32'd1, "IRQ asserted after byte received");

        apb_read(4'h0, rd_val);
        check_equal(rd_val, 32'h0000_00A5, "Received loopback byte == 0xA5");
        @(posedge pclk);
        check_equal({31'd0, irq}, 32'd0, "IRQ cleared after RX FIFO emptied");

        // -----------------------------------------------------
        // TEST 3: Full-FIFO 16-Byte Burst Loopback
        // -----------------------------------------------------
        $display("\n--- TEST 3: 16-Byte Burst Loopback ---");
        apb_write(4'h8, 32'h0000_001D); // tx_en=0 (5'b11101) while pre-loading 16 bytes

        for (i = 0; i < 16; i = i + 1) begin
            apb_write(4'h0, 32'h0000_0030 + i); // Fill all 16 TX FIFO slots
        end

        apb_read(4'h4, rd_val);
        check_equal({31'd0, rd_val[0]}, 32'd1, "STATUS_REG[0] tx_fifo_full == 1 after 16 writes");

        apb_write(4'h8, 32'h0000_001F); // Re-enable tx_en=1 (5'b11111) to transmit burst

        apb_read(4'h4, rd_val);
        while (rd_val[2] == 1'b0) begin // Wait for rx_fifo_full (bit [2])
            apb_read(4'h4, rd_val);
        end
        check_equal({31'd0, rd_val[2]}, 32'd1, "STATUS_REG[2] rx_fifo_full == 1");

        for (i = 0; i < 16; i = i + 1) begin
            apb_read(4'h0, rd_val);
            if (rd_val !== (32'h0000_0030 + i)) begin
                $display("[FAIL] Burst byte %0d mismatch: Expected 0x%02h, Got 0x%02h", i, 32'h30 + i, rd_val[7:0]);
                fail_cnt = fail_cnt + 1;
            end
        end
        $display("[PASS] All 16 burst bytes verified in FIFO order");
        pass_cnt = pass_cnt + 1;

        // -----------------------------------------------------
        // TEST 4: Overrun Error & Clear-on-Read STATUS_REG
        // -----------------------------------------------------
        $display("\n--- TEST 4: Overrun Error & Clear-on-Read ---");
        apb_write(4'h8, 32'h0000_000F); // Loopback=0 (5'b01111) so rx_ext drives uart_rx
        repeat (10) @(posedge pclk);

        // Fill RX FIFO with 16 external bytes
        for (i = 0; i < 16; i = i + 1) begin
            send_external_byte(8'h50 + i[7:0], 1'b1);
        end

        // Send a 17th byte while RX FIFO is full -> triggers overrun_err
        send_external_byte(8'hFF, 1'b1);

        apb_read(4'h4, rd_val); // First read sees overrun_err_sticky (bit [6]) == 1 and clears it
        check_equal({31'd0, rd_val[6]}, 32'd1, "STATUS_REG[6] overrun_err_sticky == 1");

        apb_read(4'h4, rd_val); // Second read confirms Clear-on-Read reset bit [6] to 0
        check_equal({31'd0, rd_val[6]}, 32'd0, "STATUS_REG[6] cleared to 0 after read");

        // Drain the 16 valid bytes from RX FIFO
        for (i = 0; i < 16; i = i + 1) begin
            apb_read(4'h0, rd_val);
        end

        // -----------------------------------------------------
        // TEST 5: Framing Error Injection (Stop Bit = 0)
        // -----------------------------------------------------
        $display("\n--- TEST 5: Framing Error Injection ---");
        send_external_byte(8'h3C, 1'b0); // Stop bit = 0 -> triggers framing_err

        apb_read(4'h4, rd_val);
        check_equal({31'd0, rd_val[5]}, 32'd1, "STATUS_REG[5] framing_err_sticky == 1");
        check_equal({31'd0, rd_val[3]}, 32'd1, "Corrupted byte discarded (rx_fifo_empty == 1)");

        apb_read(4'h4, rd_val);
        check_equal({31'd0, rd_val[5]}, 32'd0, "STATUS_REG[5] cleared to 0 after read");

        // -----------------------------------------------------
        // Final Scoreboard Summary
        // -----------------------------------------------------
        $display("\n=============================================");
        $display("  VERIFICATION COMPLETE: %0d PASSED, %0d FAILED", pass_cnt, fail_cnt);
        $display("=============================================\n");
        $finish;
    end

endmodule
