module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH      = 16  // Must be a power of 2
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  wr_en,
    input  wire                  rd_en,
    input  wire [DATA_WIDTH-1:0] din,
    output reg  [DATA_WIDTH-1:0] dout,
    output wire                  full,
    output wire                  empty
);

    localparam ADDR_WIDTH = $clog2(DEPTH);

    // Memory array (DEPTH x DATA_WIDTH)
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Pointers have 1 extra MSB bit to distinguish FULL from EMPTY
    reg [ADDR_WIDTH:0] w_ptr;
    reg [ADDR_WIDTH:0] r_ptr;

    // Write logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_ptr <= {(ADDR_WIDTH+1){1'b0}};
        end else if (wr_en && !full) begin
            mem[w_ptr[ADDR_WIDTH-1:0]] <= din;
            w_ptr <= w_ptr + 1'b1;
        end
    end

    // Read logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_ptr <= {(ADDR_WIDTH+1){1'b0}};
            dout  <= {DATA_WIDTH{1'b0}};
        end else if (rd_en && !empty) begin
            dout  <= mem[r_ptr[ADDR_WIDTH-1:0]];
            r_ptr <= r_ptr + 1'b1;
        end
    end

    // Status flags
    assign empty = (w_ptr == r_ptr);
    assign full  = (w_ptr[ADDR_WIDTH]     != r_ptr[ADDR_WIDTH]) &&
                   (w_ptr[ADDR_WIDTH-1:0] == r_ptr[ADDR_WIDTH-1:0]);

endmodule