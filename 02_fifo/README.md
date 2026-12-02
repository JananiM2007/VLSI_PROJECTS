# Parameterized Synchronous & Asynchronous FIFO (CDC)

Synthesizable, parameterized Verilog implementations of both a **Synchronous FIFO** (single clock domain) and an **Asynchronous FIFO** (dual independent clock domains using the Clifford Cummings CDC architecture with Gray-code pointers and 2-flip-flop synchronizers).

## Architecture Highlights

* **Configurable Parameters:** `DATA_WIDTH = 8`, `DEPTH = 16` (power-of-2 depths).
* **Synchronous FIFO (`sync_fifo.v`):** Uses `(ADDR_WIDTH + 1)`-bit binary pointers where the extra MSB wrap bit distinguishes `full` from `empty`, with built-in overflow and underflow protection.
* **Asynchronous FIFO (`async_fifo.v`):**
  * **Binary-to-Gray Conversion:** Ensures only 1 bit transitions per pointer increment across the clock boundary, preventing multi-bit CDC corruption.
  * **2-FF Synchronizers:** Safely transfers `w_gray` into `rclk` and `r_gray` into `wclk` to mitigate metastability.
  * **Registered Pessimistic Flags:** `full` (top 2 MSBs inverted, lower bits equal) and `empty` (all Gray bits equal) are registered in their respective clock domains.

## Verification

Verified in **Icarus Verilog** with self-checking golden-queue testbenches (`tb_sync_fifo.v` and `tb_async_fifo.v`):

* **Synchronous FIFO (`54 PASSED, 0 FAILED`):** Reset flags, full fill, overflow rejection, full drain, underflow rejection, and 20 cycles of simultaneous read/write across pointer wrap-around.
* **Asynchronous FIFO (`106 PASSED, 0 FAILED`):** Independent non-integer clock ratios (`100 MHz` vs. `38.5 MHz`), overflow/underflow protection, backpressure stress (Fast Writer → Slow Reader), and starvation stress (Slow Writer → Fast Reader).

### Synchronous FIFO Waveform
![Synchronous FIFO Waveform](sync_fifo_waveform.png)

### Asynchronous FIFO Waveform
![Asynchronous FIFO Waveform](async_fifo_waveform.png)

## Synthesis Results (Yosys — Xilinx 7-Series)

Both designs synthesized cleanly with **0 errors, 0 combinational loops, and 0 inferred latches**.

| Resource | `sync_fifo` | `async_fifo` | Role in Hardware |
| :--- | :---: | :---: | :--- |
| **BUFG** | 1 | 2 | Global clock buffers (`clk` vs. `wclk` + `rclk`) |
| **FDCE** | 18 | 47 | Async-clear FFs (pointers, `dout`, `full`, 2-FF CDC syncs) |
| **FDPE** | 0 | 1 | Async-preset FF (`empty` flag resetting to `1`) |
| **FDRE** | 128 | 128 | `16 × 8` FIFO memory array |
| **LUT2 – LUT6** | 73 | 89 | Address muxing, Binary-to-Gray logic, `full`/`empty` comparators |
| **CARRY4** | 4 | 4 | Pointer increment carry chains |
| **IBUF / OBUF** | 12 / 10 | 14 / 10 | I/O pin buffers |
| **Latches** | 0 | 0 | Verified latch-free RTL |
| **Estimated LCs** | 67 | 67 | Approximate FPGA Logic Cells |

## How to Run

```bash
# Synchronous FIFO
iverilog -o sync_fifo.vvp sync_fifo.v tb_sync_fifo.v
vvp sync_fifo.vvp
gtkwave sync_fifo_wave.vcd

# Asynchronous FIFO
iverilog -o async_fifo.vvp async_fifo.v tb_async_fifo.v
vvp async_fifo.vvp
gtkwave async_fifo_wave.vcd