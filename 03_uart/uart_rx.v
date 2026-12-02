module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick_16x,
    input  wire       rx,
    output reg  [7:0] rx_data,
    output reg        rx_done,
    output reg        rx_err
);

    localparam [1:0] IDLE  = 2'd0,
                     START = 2'd1,
                     DATA  = 2'd2,
                     STOP  = 2'd3;

    // 2-FF synchronizer + 1-cycle delay for falling-edge detection
    reg rx_sync1, rx_sync2, rx_prev;

    reg [1:0] state;
    reg [3:0] tick_cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_reg;

    // Synchronize external rx line (reset to 1 because UART idles HIGH)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
            rx_prev  <= 1'b1;
        end else begin
            rx_sync1 <= rx;
            rx_sync2 <= rx_sync1;
            rx_prev  <= rx_sync2;
        end
    end

    // 16x oversampling receiver FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= IDLE;
            tick_cnt  <= 4'd0;
            bit_idx   <= 3'd0;
            shift_reg <= 8'd0;
            rx_data   <= 8'd0;
            rx_done   <= 1'b0;
            rx_err    <= 1'b0;
        end else begin
            rx_done <= 1'b0; // Default: 1-cycle pulses
            rx_err  <= 1'b0;

            case (state)
                IDLE: begin
                    // Trigger only on a HIGH -> LOW falling edge
                    if (rx_prev == 1'b1 && rx_sync2 == 1'b0) begin
                        tick_cnt <= 4'd0;
                        state    <= START;
                    end
                end

                START: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd7) begin
                            if (rx_sync2 == 1'b0) begin
                                // Confirmed valid START bit at its midpoint
                                tick_cnt <= 4'd0;
                                bit_idx  <= 3'd0;
                                state    <= DATA;
                            end else begin
                                // Glitch / false start rejected
                                state <= IDLE;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                DATA: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            tick_cnt  <= 4'd0;
                            shift_reg <= {rx_sync2, shift_reg[7:1]}; // LSB-first shift-in
                            if (bit_idx == 3'd7) begin
                                state <= STOP;
                            end else begin
                                bit_idx <= bit_idx + 3'd1;
                            end
                        end else begin
                            tick_cnt <= tick_cnt + 4'd1;
                        end
                    end
                end

                STOP: begin
                    if (tick_16x) begin
                        if (tick_cnt == 4'd15) begin
                            if (rx_sync2 == 1'b1) begin
                                rx_data <= shift_reg;
                                rx_done <= 1'b1; // Valid frame received
                            end else begin
                                rx_err  <= 1'b1; // Framing error (STOP bit was LOW)
                            end
                            state <= IDLE;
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