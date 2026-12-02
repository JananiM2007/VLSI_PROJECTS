`timescale 1ns/1ps

module tb_sync_fifo;
    localparam DATA_WIDTH = 8;
    localparam DEPTH      = 16;

    reg                   clk = 0;
    reg                   rst_n;
    reg                   wr_en;
    reg                   rd_en;
    reg  [DATA_WIDTH-1:0] din;
    wire [DATA_WIDTH-1:0] dout;
    wire                  full;
    wire                  empty;

    // Golden reference queue
    reg [DATA_WIDTH-1:0] ref_mem [0:127];
    integer ref_wr     = 0;
    integer ref_rd     = 0;
    integer pass_count = 0;
    integer fail_count = 0;
    integer i;

    // 100 MHz clock (10 ns period)
    always #5 clk = ~clk;

    sync_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) uut (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .din(din),
        .dout(dout),
        .full(full),
        .empty(empty)
    );

    task check_flag;
        input [8*24-1:0] name;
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
        $dumpfile("sync_fifo_wave.vcd");
        $dumpvars(0, tb_sync_fifo);

        rst_n = 0;
        wr_en = 0;
        rd_en = 0;
        din   = 0;

        $display("========== Starting Synchronous FIFO Tests ==========");

        // 1. Reset state check
        repeat (2) @(posedge clk);
        #1;
        check_flag("Reset empty", empty, 1'b1);
        check_flag("Reset full",  full,  1'b0);
        rst_n = 1;

        // 2. Fill FIFO completely (16 writes)
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(negedge clk);
            wr_en = 1;
            din   = 8'hA0 + i;
            ref_mem[ref_wr] = din;
            ref_wr = ref_wr + 1;
        end
        @(negedge clk);
        wr_en = 0;
        check_flag("After 16 writes: full",  full,  1'b1);
        check_flag("After 16 writes: empty", empty, 1'b0);

        // 3. Overflow protection (write while full should be ignored)
        @(negedge clk);
        wr_en = 1;
        din   = 8'hFF;
        @(negedge clk);
        wr_en = 0;
        check_flag("Overflow attempt: still full", full, 1'b1);

        // 4. Drain FIFO completely & verify exact data order
        for (i = 0; i < DEPTH; i = i + 1) begin
            @(negedge clk);
            rd_en = 1;
            @(posedge clk);
            #1;
            if (dout === ref_mem[ref_rd]) begin
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Drain idx %0d | Got=%h Exp=%h", i, dout, ref_mem[ref_rd]);
                fail_count = fail_count + 1;
            end
            ref_rd = ref_rd + 1;
        end
        @(negedge clk);
        rd_en = 0;
        check_flag("After 16 reads: empty", empty, 1'b1);
        check_flag("After 16 reads: full",  full,  1'b0);

        // 5. Underflow protection (read while empty should be ignored)
        @(negedge clk);
        rd_en = 1;
        @(posedge clk);
        #1;
        check_flag("Underflow attempt: still empty", empty, 1'b1);
        @(negedge clk);
        rd_en = 0;

        // 6. Simultaneous Read & Write across pointer wrap-around
        // Pre-fill 8 items
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge clk);
            wr_en = 1;
            din   = 8'h10 + i;
            ref_mem[ref_wr] = din;
            ref_wr = ref_wr + 1;
        end

        // 20 cycles of simultaneous write + read (wraps pointers past DEPTH)
        for (i = 0; i < 20; i = i + 1) begin
            @(negedge clk);
            wr_en = 1;
            rd_en = 1;
            din   = 8'h50 + i;
            ref_mem[ref_wr] = din;
            ref_wr = ref_wr + 1;
            @(posedge clk);
            #1;
            if (dout === ref_mem[ref_rd]) begin
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Sim R/W idx %0d | Got=%h Exp=%h", i, dout, ref_mem[ref_rd]);
                fail_count = fail_count + 1;
            end
            ref_rd = ref_rd + 1;
        end

        // Drain remaining 8 items
        for (i = 0; i < 8; i = i + 1) begin
            @(negedge clk);
            wr_en = 0;
            rd_en = 1;
            @(posedge clk);
            #1;
            if (dout === ref_mem[ref_rd]) begin
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Final drain idx %0d | Got=%h Exp=%h", i, dout, ref_mem[ref_rd]);
                fail_count = fail_count + 1;
            end
            ref_rd = ref_rd + 1;
        end
        @(negedge clk);
        rd_en = 0;
        check_flag("Final empty", empty, 1'b1);
        check_flag("Final full",  full,  1'b0);

        $display("=====================================================");
        $display("SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("=====================================================");
        $finish;
    end
endmodule