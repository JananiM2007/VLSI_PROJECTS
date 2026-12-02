`timescale 1ns/1ps

module tb_async_fifo;
    localparam DATA_WIDTH = 8;
    localparam DEPTH      = 16;

    reg                   wclk = 0;
    reg                   wrst_n;
    reg                   wr_en;
    reg  [DATA_WIDTH-1:0] din;
    wire                  full;

    reg                   rclk = 0;
    reg                   rrst_n;
    reg                   rd_en;
    wire [DATA_WIDTH-1:0] dout;
    wire                  empty;

    // Adjustable clock half-periods (ns)
    integer w_half = 5;   // Start: 100 MHz write clock (10 ns period)
    integer r_half = 13;  // Start: ~38.5 MHz read clock (26 ns period)

    // Golden reference queue
    reg [DATA_WIDTH-1:0] ref_mem [0:127];
    integer ref_wr     = 0;
    integer ref_rd     = 0;
    integer pass_count = 0;
    integer fail_count = 0;
    integer i, w_cnt, r_cnt;

    // Independent asynchronous clocks
    always #(w_half) wclk = ~wclk;
    always #(r_half) rclk = ~rclk;

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) uut (
        .wclk(wclk),
        .wrst_n(wrst_n),
        .wr_en(wr_en),
        .din(din),
        .full(full),
        .rclk(rclk),
        .rrst_n(rrst_n),
        .rd_en(rd_en),
        .dout(dout),
        .empty(empty)
    );

    task check_flag;
        input [8*32-1:0] name;
        input            got;
        input            exp;
        begin
            if (got === exp) begin
                $display("[PASS] %0s = %b", name, got);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] %0s | Got=%b Exp=%b", name, got, exp);
                fail_count = fail_count + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("async_fifo_wave.vcd");
        $dumpvars(0, tb_async_fifo);

        wrst_n = 0;
        rrst_n = 0;
        wr_en  = 0;
        rd_en  = 0;
        din    = 0;

        $display("========== Starting Asynchronous FIFO Tests ==========");

        // 1. Reset check
        repeat (3) @(posedge wclk);
        repeat (3) @(posedge rclk);
        #1;
        check_flag("Reset empty", empty, 1'b1);
        check_flag("Reset full",  full,  1'b0);
        wrst_n = 1;
        rrst_n = 1;

        // 2. Fill completely & test overflow protection
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(negedge wclk);
            wr_en = 1;
            din   = 8'hA0 + i;
            ref_mem[ref_wr] = din;
            ref_wr = ref_wr + 1;
        end
        @(negedge wclk);
        wr_en = 0;
        check_flag("After 16 writes: full", full, 1'b1);

        // Attempt overflow write
        @(negedge wclk);
        wr_en = 1;
        din   = 8'hFF;
        @(negedge wclk);
        wr_en = 0;
        check_flag("Overflow attempt: still full", full, 1'b1);

        // Wait for 2-FF sync into rclk domain
        repeat (3) @(posedge rclk);
        #1;
        check_flag("After CDC sync: empty deasserted", empty, 1'b0);

        // 3. Drain completely & test underflow protection
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(negedge rclk);
            rd_en = 1;
            @(posedge rclk);
            #1;
            if (dout === ref_mem[ref_rd]) begin
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Drain idx %0d | Got=%h Exp=%h", i, dout, ref_mem[ref_rd]);
                fail_count = fail_count + 1;
            end
            ref_rd = ref_rd + 1;
        end
        @(negedge rclk);
        rd_en = 0;
        check_flag("After 16 reads: empty", empty, 1'b1);

        // Attempt underflow read
        @(negedge rclk);
        rd_en = 1;
        @(posedge rclk);
        #1;
        check_flag("Underflow attempt: still empty", empty, 1'b1);
        @(negedge rclk);
        rd_en = 0;

        // Wait for 2-FF sync into wclk domain
        repeat (3) @(posedge wclk);
        #1;
        check_flag("After CDC sync: full deasserted", full, 1'b0);

        // 4. Concurrent CDC Stream: Fast Writer (100 MHz) -> Slow Reader (38.5 MHz)
        $display("--- Streaming 40 bytes: Fast Writer (100 MHz) -> Slow Reader (38.5 MHz) ---");
        w_cnt = 0;
        r_cnt = 0;
        fork
            begin : fast_writer
                while (w_cnt < 40) begin
                    @(negedge wclk);
                    if (!full) begin
                        wr_en = 1;
                        din   = 8'h20 + w_cnt;
                        ref_mem[ref_wr] = din;
                        ref_wr = ref_wr + 1;
                        w_cnt  = w_cnt + 1;
                    end else begin
                        wr_en = 0;
                    end
                end
                @(negedge wclk);
                wr_en = 0;
            end

            begin : slow_reader
                while (r_cnt < 40) begin
                    @(negedge rclk);
                    if (!empty) begin
                        rd_en = 1;
                        @(posedge rclk);
                        #1;
                        if (dout === ref_mem[ref_rd]) begin
                            pass_count = pass_count + 1;
                        end else begin
                            $display("[FAIL] FastW->SlowR idx %0d | Got=%h Exp=%h",
                                     r_cnt, dout, ref_mem[ref_rd]);
                            fail_count = fail_count + 1;
                        end
                        ref_rd = ref_rd + 1;
                        r_cnt  = r_cnt + 1;
                    end else begin
                        rd_en = 0;
                    end
                end
                @(negedge rclk);
                rd_en = 0;
            end
        join

        // 5. Concurrent CDC Stream: Slow Writer (38.5 MHz) -> Fast Reader (100 MHz)
        $display("--- Streaming 40 bytes: Slow Writer (38.5 MHz) -> Fast Reader (100 MHz) ---");
        w_half = 13;
        r_half = 5;
        w_cnt  = 0;
        r_cnt  = 0;
        fork
            begin : slow_writer
                while (w_cnt < 40) begin
                    @(negedge wclk);
                    if (!full) begin
                        wr_en = 1;
                        din   = 8'h60 + w_cnt;
                        ref_mem[ref_wr] = din;
                        ref_wr = ref_wr + 1;
                        w_cnt  = w_cnt + 1;
                    end else begin
                        wr_en = 0;
                    end
                end
                @(negedge wclk);
                wr_en = 0;
            end

            begin : fast_reader
                while (r_cnt < 40) begin
                    @(negedge rclk);
                    if (!empty) begin
                        rd_en = 1;
                        @(posedge rclk);
                        #1;
                        if (dout === ref_mem[ref_rd]) begin
                            pass_count = pass_count + 1;
                        end else begin
                            $display("[FAIL] SlowW->FastR idx %0d | Got=%h Exp=%h",
                                     r_cnt, dout, ref_mem[ref_rd]);
                            fail_count = fail_count + 1;
                        end
                        ref_rd = ref_rd + 1;
                        r_cnt  = r_cnt + 1;
                    end else begin
                        rd_en = 0;
                    end
                end
                @(negedge rclk);
                rd_en = 0;
            end
        join

        repeat (4) @(posedge wclk);
        repeat (4) @(posedge rclk);
        #1;
        check_flag("Final empty", empty, 1'b1);
        check_flag("Final full",  full,  1'b0);

        $display("======================================================");
        $display("SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("======================================================");
        $finish;
    end
endmodule