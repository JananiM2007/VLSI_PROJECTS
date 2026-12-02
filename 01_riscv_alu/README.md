# Parameterized 32-bit RV32I Digital ALU

A synthesizable, parameterized 32-bit combinational Arithmetic Logic Unit (ALU) in Verilog, designed to match the **RISC-V RV32I** base integer instruction set with status flags (`Zero`, `Carry`, `Overflow`, `Negative`).

## Supported Operations

| `alu_ctrl` | Operation | Description |
| :--- | :--- | :--- |
| `4'b0000` | **ADD** | Addition with carry-out & signed overflow |
| `4'b0001` | **SUB** | Subtraction with borrow & signed overflow |
| `4'b0010` | **AND** | Bitwise AND |
| `4'b0011` | **OR** | Bitwise OR |
| `4'b0100` | **XOR** | Bitwise XOR |
| `4'b0101` | **SLL** | Shift Left Logical (`b[4:0]`) |
| `4'b0110` | **SRL** | Shift Right Logical (`b[4:0]`) |
| `4'b0111` | **SRA** | Shift Right Arithmetic (sign-extended) |
| `4'b1000` | **SLT** | Set Less Than (Signed) |
| `4'b1001` | **SLTU** | Set Less Than (Unsigned) |

## Verification

Verified using a self-checking testbench (`tb_alu.v`) in **Icarus Verilog** covering all 10 operations plus boundary cases (unsigned carry wrap-around, 2's complement signed overflow, arithmetic sign extension, signed vs. unsigned comparison, and invalid opcode default handling).

* **Result:** `16 PASSED, 0 FAILED`

![ALU Simulation Waveform](waveform.png)

## Synthesis Results (Yosys — Xilinx 7-Series)

Synthesized using `yosys -p "read_verilog alu.v; synth_xilinx -top alu; stat"` with **0 errors, 0 combinational loops, and 0 inferred latches**.

| Resource | Count | Role in Hardware |
| :--- | :---: | :--- |
| **IBUF** | 68 | Input buffers (`a[31:0]`, `b[31:0]`, `alu_ctrl[3:0]`) |
| **OBUF** | 36 | Output buffers (`result[31:0]`, 4 status flags) |
| **LUT2 – LUT6** | 517 | Logic gates, barrel shifter, comparator, and operation mux |
| **CARRY4** | 20 | 4-bit carry chains for `ADD`, `SUB`, `SLT`, `SLTU` |
| **MUXF7 / MUXF8** | 9 / 4 | Wide selection multiplexers |
| **Latches / FFs** | 0 | Pure combinational logic verified |
| **Estimated LCs** | 426 | Approximate FPGA Logic Cells |

## How to Run

```bash
iverilog -o alu_sim.vvp alu.v tb_alu.v
vvp alu_sim.vvp
gtkwave alu_wave.vcd