`timescale 1ns/1ps

module tb_uart;
    localparam integer CLK_FREQ  = 50_000_000;
    localparam integer BAUD_RATE = 115_200;
    localparam integer DIVISOR   = CLK_FREQ / (BAUD_RATE * 16); // 27
    localparam integer BIT_CLKS  = DIVISOR * 16;                // 432 clocks per bit

    reg        clk = 0;
    reg        rst_n;
    reg        tx_start;
    reg  [7:0] tx_data;
    wire       tx;
    wire       tx_busy;
    wire       tx_done;

    reg        loopback_en;
    reg        rx_manual;
    wire       rx = loopback_en ? tx : rx_manual;

    wire [7:0] rx_data;
    wire       rx_done;
    wire       rx_err;

    integer pass_count = 0;
    integer fail_count = 0;
    integer i, c;
    reg     seen_done, seen_err;
    reg [7:0] bad_byte;

    // 50 MHz system clock (20 ns period)
    always #10 clk = ~clk;

    uart_top #(
        .CLK_FREQ (CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) uut (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_start (tx_start),
        .tx_data  (tx_data),
        .tx       (tx),
        .tx_busy  (tx_busy),
        .tx_done  (tx_done),
        .rx       (rx),
        .rx_data  (rx_data),
        .rx_done  (rx_done),
        .rx_err   (rx_err)
    );

    // Send a byte over TX->RX loopback and verify exact reception
    task send_and_check;
        input [7:0] byte_val;
        reg         got_done;
        reg         got_err;
        reg   [7:0] cap_data;
        begin
            got_done = 1'b0;
            got_err  = 1'b0;
            cap_data = 8'h00;

            @(negedge clk);
            tx_data  = byte_val;
            tx_start = 1'b1;
            @(negedge clk);
            tx_start = 1'b0;

            fork
                begin : wait_tx
                    @(posedge tx_done);
                end
                begin : wait_rx
                    @(posedge rx_done or posedge rx_err);
                    #1; // Let NBA outputs settle
                    if (rx_done) begin
                        got_done = 1'b1;
                        cap_data = rx_data;
                    end
                    if (rx_err) begin
                        got_err = 1'b1;
                    end
                end
            join

            if (got_done && !got_err && (cap_data === byte_val)) begin
                $display("[PASS] Loopback 0x%02h | rx_data=0x%02h", byte_val, cap_data);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Loopback 0x%02h | got=0x%02h rx_done=%b rx_err=%b",
                         byte_val, cap_data, got_done, got_err);
                fail_count = fail_count + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("uart_wave.vcd");
        $dumpvars(0, tb_uart);

        rst_n       = 0;
        tx_start    = 0;
        tx_data     = 8'h00;
        loopback_en = 1;
        rx_manual   = 1;

        $display("========== Starting UART TX/RX Controller Tests ==========");

        // 1. Reset idle state check
        repeat (5) @(posedge clk);
        #1;
        if (tx === 1'b1 && tx_busy === 1'b0) begin
            $display("[PASS] Reset TX idle (tx=1, tx_busy=0)");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] Reset TX idle | tx=%b tx_busy=%b", tx, tx_busy);
            fail_count = fail_count + 1;
        end

        if (rx_done === 1'b0 && rx_err === 1'b0) begin
            $display("[PASS] Reset RX idle (rx_done=0, rx_err=0)");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] Reset RX idle | rx_done=%b rx_err=%b", rx_done, rx_err);
            fail_count = fail_count + 1;
        end

        rst_n = 1;
        repeat (5) @(posedge clk);

        // 2. Back-to-back loopback tests (alternating, extremes, asymmetric LSB-first)
        send_and_check(8'h55);
        send_and_check(8'hAA);
        send_and_check(8'h00);
        send_and_check(8'hFF);
        send_and_check(8'hA3);
        send_and_check(8'h5C);
        send_and_check(8'h0F);
        send_and_check(8'hF0);

        // 3. False start-bit glitch rejection (LOW for only 3 ticks < 7 ticks)
        loopback_en = 0;
        rx_manual   = 1;
        repeat (20) @(posedge clk);

        seen_done = 0;
        seen_err  = 0;
        rx_manual = 0;
        repeat (3 * DIVISOR) @(posedge clk);
        rx_manual = 1;

        for (c = 0; c < (2 * BIT_CLKS); c = c + 1) begin
            @(posedge clk);
            #1;
            if (rx_done) seen_done = 1;
            if (rx_err)  seen_err  = 1;
        end

        if (!seen_done && !seen_err) begin
            $display("[PASS] False start-bit glitch rejected");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] Glitch triggered RX | rx_done=%b rx_err=%b", seen_done, seen_err);
            fail_count = fail_count + 1;
        end

        // 4. Framing error test (valid START + 8'h3C + invalid STOP=0)
        seen_done = 0;
        seen_err  = 0;
        bad_byte  = 8'h3C;

        // START bit (0)
        rx_manual = 0;
        repeat (BIT_CLKS) @(posedge clk);

        // 8 data bits (LSB first)
        for (i = 0; i < 8; i = i + 1) begin
            rx_manual = bad_byte[i];
            repeat (BIT_CLKS) @(posedge clk);
        end

        // Corrupted STOP bit (0 instead of 1)
        rx_manual = 0;
        for (c = 0; c < BIT_CLKS; c = c + 1) begin
            @(posedge clk);
            #1;
            if (rx_done) seen_done = 1;
            if (rx_err)  seen_err  = 1;
        end

        // Return line to idle HIGH
        rx_manual = 1;
        repeat (BIT_CLKS) @(posedge clk);

        if (seen_err && !seen_done) begin
            $display("[PASS] Framing error detected (rx_err=1, rx_done=0)");
            pass_count = pass_count + 1;
        end else begin
            $display("[FAIL] Framing error test | rx_done=%b rx_err=%b", seen_done, seen_err);
            fail_count = fail_count + 1;
        end

        // 5. Recovery check after framing error
        loopback_en = 1;
        repeat (10) @(posedge clk);
        send_and_check(8'h7E);

        $display("==========================================================");
        $display("SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("==========================================================");
        $finish;
    end
endmodule