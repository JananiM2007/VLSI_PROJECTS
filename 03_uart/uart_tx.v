module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick_16x,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg        tx,
    output wire       tx_busy,
    output reg        tx_done
);

    localparam [1:0] IDLE  = 2'd0,
                     START = 2'd1,
                     DATA  = 2'd2,
                     STOP  = 2'd3;

    reg [1:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] data_buf;

    assign tx_busy = (state != IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= IDLE;
            tick_cnt <= 4'd0;
            bit_idx  <= 3'd0;
            data_buf <= 8'd0;
            tx       <= 1'b1; // UART line idles HIGH
            tx_done  <= 1'b0;
        end else begin
            tx_done <= 1'b0; // Default: 1-cycle completion pulse

            case (state)
                IDLE: begin
                    tx <= 1'b1;
                    if (tx_start) begin
                        data_buf <= tx_data;
                        tick_cnt <= 4'd0;
                        tx       <= 1'b0; // Drive START bit immediately
                        state    <= START;
                    end
                end

                START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            bit_idx  <= 3'd0;
                            tx       <= data_buf[0]; // Drive LSB first
                            state    <= DATA;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt <= 4'd0;
                            if (bit_idx == 3'd7) begin
                                tx    <= 1'b1; // Drive STOP bit
                                state <= STOP;
                            end else begin
                                bit_idx <= bit_idx + 3'd1;
                                tx      <= data_buf[bit_idx + 3'd1];
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                STOP: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tx_done <= 1'b1;
                            state   <= IDLE;
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule