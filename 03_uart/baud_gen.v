module baud_gen #(
    parameter integer CLK_FREQ  = 50_000_000, // 50 MHz system clock
    parameter integer BAUD_RATE = 115_200     // Standard UART baud rate
)(
    input  wire clk,
    input  wire rst_n,
    output reg  tick_16x
);

    // Number of system clocks per 16x oversampling tick
    localparam integer DIVISOR = CLK_FREQ / (BAUD_RATE * 16);
    localparam integer CNT_W   = (DIVISOR > 1) ? $clog2(DIVISOR) : 1;

    reg [CNT_W-1:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt      <= {CNT_W{1'b0}};
            tick_16x <= 1'b0;
        end else if (cnt == DIVISOR - 1) begin
            cnt      <= {CNT_W{1'b0}};
            tick_16x <= 1'b1;
        end else begin
            cnt      <= cnt + 1'b1;
            tick_16x <= 1'b0;
        end
    end

endmodule