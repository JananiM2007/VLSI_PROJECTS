`timescale 1ns/1ps

module tb_alu;
    localparam WIDTH = 32;

    reg  [WIDTH-1:0] a;
    reg  [WIDTH-1:0] b;
    reg  [3:0]       alu_ctrl;
    wire [WIDTH-1:0] result;
    wire             zero;
    wire             carry;
    wire             overflow;
    wire             negative;

    // Localparams matching alu.v
    localparam ALU_ADD  = 4'b0000;
    localparam ALU_SUB  = 4'b0001;
    localparam ALU_AND  = 4'b0010;
    localparam ALU_OR   = 4'b0011;
    localparam ALU_XOR  = 4'b0100;
    localparam ALU_SLL  = 4'b0101;
    localparam ALU_SRL  = 4'b0110;
    localparam ALU_SRA  = 4'b0111;
    localparam ALU_SLT  = 4'b1000;
    localparam ALU_SLTU = 4'b1001;

    integer pass_count = 0;
    integer fail_count = 0;

    // Instantiate the Unit Under Test (UUT)
    alu #(.WIDTH(WIDTH)) uut (
        .a(a),
        .b(b),
        .alu_ctrl(alu_ctrl),
        .result(result),
        .zero(zero),
        .carry(carry),
        .overflow(overflow),
        .negative(negative)
    );

    // Reusable self-checking task
    task check_alu;
        input [8*20-1:0] test_name;
        input [WIDTH-1:0] in_a;
        input [WIDTH-1:0] in_b;
        input [3:0]       ctrl;
        input [WIDTH-1:0] exp_res;
        input             exp_zero;
        input             exp_carry;
        input             exp_ovf;
        input             exp_neg;
        begin
            a = in_a;
            b = in_b;
            alu_ctrl = ctrl;
            #10; // Wait 10ns for combinational logic to settle

            if (result   === exp_res   &&
                zero     === exp_zero  &&
                carry    === exp_carry &&
                overflow === exp_ovf   &&
                negative === exp_neg) begin
                $display("[PASS] %0s | res=%h Z=%b C=%b V=%b N=%b",
                         test_name, result, zero, carry, overflow, negative);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] %0s", test_name);
                $display("       Got: res=%h Z=%b C=%b V=%b N=%b",
                         result, zero, carry, overflow, negative);
                $display("       Exp: res=%h Z=%b C=%b V=%b N=%b",
                         exp_res, exp_zero, exp_carry, exp_ovf, exp_neg);
                fail_count = fail_count + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("alu_wave.vcd");
        $dumpvars(0, tb_alu);

        $display("========== Starting 32-bit RV32I ALU Tests ==========");

        // Arithmetic & Flag Edge Cases
        check_alu("ADD normal",       32'd10,         32'd25,         ALU_ADD,  32'd35,         0, 0, 0, 0);
        check_alu("ADD carry+zero",   32'hFFFF_FFFF,  32'd1,          ALU_ADD,  32'h0000_0000,  1, 1, 0, 0);
        check_alu("ADD signed ovf",   32'h7FFF_FFFF,  32'd1,          ALU_ADD,  32'h8000_0000,  0, 0, 1, 1);

        check_alu("SUB normal",       32'd50,         32'd20,         ALU_SUB,  32'd30,         0, 0, 0, 0);
        check_alu("SUB zero",         32'd20,         32'd20,         ALU_SUB,  32'd0,          1, 0, 0, 0);
        check_alu("SUB borrow",       32'd5,          32'd10,         ALU_SUB,  32'hFFFF_FFFB,  0, 1, 0, 1);
        check_alu("SUB signed ovf",   32'h8000_0000,  32'd1,          ALU_SUB,  32'h7FFF_FFFF,  0, 0, 1, 0);

        // Bitwise Logic
        check_alu("AND",              32'hF0F0_AA55,  32'h0FF0_00FF,  ALU_AND,  32'h00F0_0055,  0, 0, 0, 0);
        check_alu("OR",               32'hF000_0005,  32'h00F0_00A0,  ALU_OR,   32'hF0F0_00A5,  0, 0, 0, 1);
        check_alu("XOR",              32'hAAAA_5555,  32'hFFFF_FFFF,  ALU_XOR,  32'h5555_AAAA,  0, 0, 0, 0);

        // Shifts
        check_alu("SLL",              32'h0000_0001,  32'd4,          ALU_SLL,  32'h0000_0010,  0, 0, 0, 0);
        check_alu("SRL",              32'h8000_0000,  32'd4,          ALU_SRL,  32'h0800_0000,  0, 0, 0, 0);
        check_alu("SRA sign-extend",  32'h8000_0000,  32'd4,          ALU_SRA,  32'hF800_0000,  0, 0, 0, 1);

        // Comparisons
        check_alu("SLT (-1 < 1)",     32'hFFFF_FFFF,  32'd1,          ALU_SLT,  32'd1,          0, 0, 0, 0);
        check_alu("SLTU (max < 1)",   32'hFFFF_FFFF,  32'd1,          ALU_SLTU, 32'd0,          1, 0, 0, 0);

        // Default / Invalid Opcode
        check_alu("DEFAULT opcode",   32'd123,        32'd456,        4'b1111,  32'd0,          1, 0, 0, 0);

        $display("=====================================================");
        $display("SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("=====================================================");
        $finish;
    end
endmodule