# Synthesizable 8N1 UART TX/RX Controller (16x Oversampling)

A modular, synthesizable **UART (Universal Asynchronous Receiver-Transmitter)** controller in Verilog supporting standard **8N1 framing** (1 Start bit, 8 Data bits LSB-first, No Parity, 1 Stop bit) at `115,200` baud from a `50 MHz` system clock.

## Architecture

| Module | File | Role |
| :--- | :--- | :--- |
| **Baud Rate Generator** | `baud_gen.v` | Generates a single-cycle `16x` oversampling enable tick (`DIVISOR = 27`, `0.47%` baud error) |
| **UART Transmitter** | `uart_tx.v` | 4-state FSM (`IDLE → START → DATA → STOP`) with latched input buffer and glitch-free registered `tx` output |
| **UART Receiver** | `uart_rx.v` | 2-FF synchronizer, falling-edge start detection, mid-bit `16x` sampling (`tick 7` / `tick 15`), glitch rejection, and framing error detection |
| **Top Wrapper** | `uart_top.v` | Integrates `baud_gen`, `uart_tx`, and `uart_rx` in a single clock domain |

## Verification

Verified in **Icarus Verilog** with a self-checking testbench (`tb_uart.v`) running at `50 MHz` / `115,200 baud`:

* **Result:** `13 PASSED, 0 FAILED`
* **Test Coverage:**
  * Reset idle states (`tx = 1`, `tx_busy = 0`, `rx_done = 0`, `rx_err = 0`)
  * 8 back-to-back full-duplex loopback patterns (`0x55`, `0xAA`, `0x00`, `0xFF`, `0xA3`, `0x5C`, `0x0F`, `0xF0`)
  * False start-bit glitch rejection (3-tick noise pulse ignored)
  * Framing error detection (corrupted `STOP = 0` flags `rx_err = 1`, suppresses `rx_done`)
  * Post-error recovery (`0x7E` received cleanly via falling-edge start detection)

![UART Simulation Waveform](uart_waveform.png)

## Synthesis Results (Yosys — Xilinx 7-Series)

Synthesized using `yosys -p "read_verilog baud_gen.v uart_tx.v uart_rx.v uart_top.v; synth_xilinx -top uart_top; stat"` with **0 errors, 0 combinational loops, and 0 inferred latches**.

| Resource | `baud_gen` | `uart_tx` | `uart_rx` | **Total (`uart_top`)** |
| :--- | :---: | :---: | :---: | :---: |
| **BUFG** | — | — | — | **1** |
| **FDCE** | 6 | 18 | 28 | **52** |
| **FDPE** | 0 | 1 | 4 | **5** |
| **LUT2 – LUT6** | 6 | 22 | 23 | **51** |
| **CARRY4** | 1 | 2 | 2 | **5** |
| **IBUF / OBUF** | — | — | — | **12 / 13** |
| **Latches** | 0 | 0 | 0 | **0** |
| **Estimated LCs** | 5 | 14 | 16 | **35** |

## How to Run

```bash
iverilog -o uart_sim.vvp baud_gen.v uart_tx.v uart_rx.v uart_top.v tb_uart.v
vvp uart_sim.vvp
gtkwave uart_wave.vcd