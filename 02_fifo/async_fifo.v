module async_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16  // Must be a power of 2 (minimum 4)
)(
    // Write clock domain
    input  wire                  wclk,
    input  wire                  wrst_n,
    input  wire                  wr_en,
    input  wire [DATA_WIDTH-1:0] din,
    output reg                   full,

    // Read clock domain
    input  wire                  rclk,
    input  wire                  rrst_n,
    input  wire                  rd_en,
    output reg  [DATA_WIDTH-1:0] dout,
    output reg                   empty
);

    localparam ADDR_WIDTH = $clog2(DEPTH);

    // Dual-port memory array
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Binary and Gray pointers (1 extra MSB for wrap detection)
    reg  [ADDR_WIDTH:0] w_bin, w_gray;
    reg  [ADDR_WIDTH:0] r_bin, r_gray;

    wire [ADDR_WIDTH:0] w_bin_next, w_gray_next;
    wire [ADDR_WIDTH:0] r_bin_next, r_gray_next;

    // 2-FF CDC synchronizer registers
    reg  [ADDR_WIDTH:0] r_gray_sync1, r_gray_sync2; // Read ptr synced into wclk
    reg  [ADDR_WIDTH:0] w_gray_sync1, w_gray_sync2; // Write ptr synced into rclk

    wire full_val;
    wire empty_val;

    // =========================================================================
    // WRITE CLOCK DOMAIN (wclk)
    // =========================================================================

    // Next binary & Gray write pointers
    assign w_bin_next  = w_bin + {{ADDR_WIDTH{1'b0}}, (wr_en & ~full)};
    assign w_gray_next = (w_bin_next >> 1) ^ w_bin_next;

    // Full condition in Gray code: top 2 MSBs inverted, remaining bits equal
    assign full_val = (w_gray_next == {~r_gray_sync2[ADDR_WIDTH:ADDR_WIDTH-1],
                                        r_gray_sync2[ADDR_WIDTH-2:0]});

    // Write pointer, full flag, and memory write
    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            w_bin  <= {(ADDR_WIDTH+1){1'b0}};
            w_gray <= {(ADDR_WIDTH+1){1'b0}};
            full   <= 1'b0;
        end else begin
            w_bin  <= w_bin_next;
            w_gray <= w_gray_next;
            full   <= full_val;
            if (wr_en && !full) begin
                mem[w_bin[ADDR_WIDTH-1:0]] <= din;
            end
        end
    end

    // 2-FF synchronizer: bring r_gray into wclk domain
    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            r_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
            r_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            r_gray_sync1 <= r_gray;
            r_gray_sync2 <= r_gray_sync1;
        end
    end

    // =========================================================================
    // READ CLOCK DOMAIN (rclk)
    // =========================================================================

    // Next binary & Gray read pointers
    assign r_bin_next  = r_bin + {{ADDR_WIDTH{1'b0}}, (rd_en & ~empty)};
    assign r_gray_next = (r_bin_next >> 1) ^ r_bin_next;

    // Empty condition in Gray code: all bits equal
    assign empty_val = (r_gray_next == w_gray_sync2);

    // Read pointer, empty flag, and memory read
    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            r_bin  <= {(ADDR_WIDTH+1){1'b0}};
            r_gray <= {(ADDR_WIDTH+1){1'b0}};
            empty  <= 1'b1;
            dout   <= {DATA_WIDTH{1'b0}};
        end else begin
            r_bin  <= r_bin_next;
            r_gray <= r_gray_next;
            empty  <= empty_val;
            if (rd_en && !empty) begin
                dout <= mem[r_bin[ADDR_WIDTH-1:0]];
            end
        end
    end

    // 2-FF synchronizer: bring w_gray into rclk domain
    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            w_gray_sync1 <= {(ADDR_WIDTH+1){1'b0}};
            w_gray_sync2 <= {(ADDR_WIDTH+1){1'b0}};
        end else begin
            w_gray_sync1 <= w_gray;
            w_gray_sync2 <= w_gray_sync1;
        end
    end

endmodule