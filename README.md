# AMBA APB3 UART Controller IP

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![HDL: Verilog/SystemVerilog](https://img.shields.io/badge/HDL-Verilog%2FSystemVerilog-orange.svg)](#)
[![Bus: AMBA APB3](https://img.shields.io/badge/Bus-AMBA%20APB3-green.svg)](#)
[![Simulator: Icarus Verilog](https://img.shields.io/badge/Simulator-Icarus%20Verilog-purple.svg)](#)

A production-quality, fully synthesizable **UART Controller IP** with an **AMBA APB3 slave** bus interface, written in pure Verilog/SystemVerilog. Features programmable baud rate with 16× oversampling, 16-deep synchronous TX/RX FIFOs, internal loopback mode, 3-sample majority voting receiver, and a comprehensive self-checking testbench.

---

## Key Features

| Feature | Description |
|---|---|
| **AMBA APB3 Slave** | Zero-wait-state compliant slave with `pready` always asserted |
| **Programmable Baud Rate** | 16-bit divisor register; default 115200 baud @ 50 MHz `pclk` |
| **16× Oversampling** | Accurate bit-center sampling via `baud_gen` tick generation |
| **3-Sample Majority Voting** | Noise-immune RX sampling at ticks 7, 8, 9 of each 16-tick window |
| **16-Deep FIFOs** | Parameterizable synchronous FWFT FIFOs for both TX and RX paths |
| **Internal Loopback** | `CTRL_REG[4]` routes TX output back to RX input for self-test |
| **Error Detection** | Framing error (invalid stop bit) and overrun error (RX FIFO full) |
| **Sticky Error Flags** | Latched in `STAT_REG`, automatically cleared on read (CoR) |
| **Level-Sensitive IRQ** | Asserted when RX FIFO is non-empty and `CTRL_REG[3]` (irq_en) is set |
| **Fully Parameterized** | `FIFO_DEPTH` parameter at top level (default 16) |

---

## Architecture

```
                        uart_apb_top (Top Module)
  ┌──────────────────────────────────────────────────────────────────────┐
  │                                                                      │
  │  APB3 Bus                                                            │
  │  ─────────                                                           │
  │  pclk ──────────────────────────────────────────────────────► clk    │
  │  presetn ───────────────────────────────────────────────────► rst_n  │
  │  psel ──────┐                                                        │
  │  penable ───┤                                                        │
  │  pwrite ────┤   ┌────────────────┐    ctrl_reg[4:0]                  │
  │  paddr ─────┼──►│                │───────────────────────────►       │
  │  pwdata ────┤   │  apb_reg_if    │    baud_div[15:0]                 │
  │  prdata ◄───┤   │  (Register     │──────────┐                       │
  │  pready ◄───┤   │   Bank)        │          │                       │
  │  irq ◄──────┘   │                │          │                       │
  │                  └──┬────┬───────┘          │                       │
  │                     │    │                   │                       │
  │               wr_en │    │ rd_en       ┌─────▼──────┐               │
  │               wr_data    │ rd_data     │            │               │
  │                     │    │             │  baud_gen   │               │
  │              ┌──────▼──┐ │             │  (16x Tick  │               │
  │              │         │ │             │  Generator) │               │
  │              │ TX FIFO │ │             └─────┬──────┘               │
  │              │ (16x8)  │ │                   │ tick_16x             │
  │              └────┬────┘ │                   │                      │
  │                   │      │            ┌──────┴──────┐               │
  │              ┌────▼────┐ │            │             │               │
  │              │         │ │      ┌─────▼─────┐ ┌────▼─────┐         │
  │  tx ◄────────┤ uart_tx │ │      │  uart_tx  │ │  uart_rx │         │
  │              │         │ │      │(Serializer)│ │(Deser.+  │         │
  │              └─────────┘ │      └───────────┘ │ Majority │         │
  │                          │                     │  Voter)  │         │
  │                   ┌──────┴──┐                  └────┬────┘         │
  │                   │         │                       │               │
  │                   │ RX FIFO │◄──────────────────────┘               │
  │                   │ (16x8)  │                                       │
  │                   └─────────┘      Loopback Mux                    │
  │                                    ┌─────────┐                     │
  │  rx ───────────────────────────────┤ 0       │                     │
  │                                    │   MUX   ├──► rx_in (to uart_rx)│
  │  tx (internal) ────────────────────┤ 1       │                     │
  │                                    └────┬────┘                     │
  │                                    ctrl_reg[4]                      │
  │                                    (loopback_en)                    │
  └──────────────────────────────────────────────────────────────────────┘
```

### Sub-Module Summary

| # | Module | File | Description |
|---|--------|------|-------------|
| 1 | `apb_reg_if` | `rtl/apb_reg_if.v` | APB3 slave register bank: DATA, STATUS, CTRL, BAUD registers |
| 2 | `baud_gen` | `rtl/baud_gen.v` | Programmable 16× oversampling baud tick generator |
| 3 | `sync_fifo` | `rtl/sync_fifo.v` | Parameterizable synchronous FWFT FIFO (used for TX & RX) |
| 4 | `uart_tx` | `rtl/uart_tx.v` | UART transmitter: parallel-to-serial with start/data/stop framing |
| 5 | `uart_rx` | `rtl/uart_rx.v` | UART receiver: 16× oversampling, 3-sample majority voting, error detection |

---

## APB3 Register Map

**Base Address:** Directly mapped via `paddr[3:0]`

### 0x0 — `DATA_REG` (TX Write / RX Read)

| Bits | Access | Reset | Description |
|------|--------|-------|-------------|
| [7:0] | W | — | **TX Data**: Write pushes byte into TX FIFO |
| [7:0] | R | — | **RX Data**: Read pops byte from RX FIFO |
| [31:8] | — | 0 | Reserved (read as zero) |

### 0x4 — `STAT_REG` (Status, Read-Only, Clear-on-Read for error bits)

| Bit | Access | Reset | Field | Description |
|-----|--------|-------|-------|-------------|
| [0] | R | 0 | `tx_fifo_full` | TX FIFO is full (16/16 entries used) |
| [1] | R | 0 | `tx_fifo_empty` | TX FIFO is empty |
| [2] | R | 0 | `rx_fifo_full` | RX FIFO is full (16/16 entries used) |
| [3] | R | 0 | `rx_fifo_empty` | RX FIFO is empty |
| [4] | R | 0 | `tx_busy` | TX serializer is actively transmitting |
| [5] | R/CoR | 0 | `framing_err_sticky` | Framing error detected (invalid stop bit). **Cleared on read.** |
| [6] | R/CoR | 0 | `overrun_err_sticky` | Overrun error (byte arrived while RX FIFO full). **Cleared on read.** |
| [31:7] | R | 0 | — | Reserved |

### 0x8 — `CTRL_REG` (Control, Read/Write)

| Bit | Access | Reset | Field | Description |
|-----|--------|-------|-------|-------------|
| [0] | R/W | 0 | `uart_en` | Global UART enable (gates baud generator) |
| [1] | R/W | 0 | `tx_en` | TX path enable |
| [2] | R/W | 0 | `rx_en` | RX path enable |
| [3] | R/W | 0 | `irq_en` | RX data available interrupt enable |
| [4] | R/W | 0 | `loopback_en` | Internal loopback: TX output → RX input |
| [31:5] | R | 0 | — | Reserved |

### 0xC — `BAUD_REG` (Baud Rate Divisor, Read/Write)

| Bits | Access | Reset | Description |
|------|--------|-------|-------------|
| [15:0] | R/W | 27 | Baud clock divisor. Baud rate = `pclk / (baud_div × 16)`. Default: 50 MHz / (27 × 16) ≈ 115200 baud |
| [31:16] | R | 0 | Reserved |

**Common Baud Rate Divisor Table (50 MHz `pclk`):**

| Baud Rate | `baud_div` Value | Actual Baud | Error |
|-----------|-----------------|-------------|-------|
| 9600 | 326 | 9585 | −0.16% |
| 19200 | 163 | 19172 | −0.15% |
| 38400 | 81 | 38580 | +0.47% |
| 57600 | 54 | 57870 | +0.47% |
| 115200 | 27 | 115741 | +0.47% |

---

## Directory Structure

```
AMBA-APB3-UART-Controller-IP/
├── rtl/                          # Synthesizable RTL source files
│   ├── uart_apb_top.sv           #   Top-level integration module
│   ├── apb_reg_if.v              #   APB3 slave register interface
│   ├── baud_gen.v                #   Programmable baud rate generator
│   ├── sync_fifo.v               #   Synchronous FWFT FIFO
│   ├── uart_tx.v                 #   UART transmitter (serializer)
│   └── uart_rx.v                 #   UART receiver (deserializer)
│
├── tb/                           # Verification / testbench
│   └── tb_uart_apb_top.sv        #   Self-checking SystemVerilog testbench
│
├── sim/                          # Simulation scripts & outputs
│   └── run_sim.sh                #   One-command compile + run script
│
├── docs/                         # Documentation (datasheets, diagrams)
│   └── (reserved for future use)
│
├── Makefile                      # GNU Make: compile, simulate, waveform
├── LICENSE                       # MIT License
├── .gitignore                    # Ignores VCD, VVP, build artifacts
└── README.md                     # This file
```

---

## Getting Started

### Prerequisites

- [Icarus Verilog](http://iverilog.icarus.com/) (`iverilog` ≥ 11.0 recommended)
- [GTKWave](http://gtkwave.sourceforge.net/) (optional, for waveform viewing)
- GNU Make (optional, for `Makefile` targets)

### Quick Start — Using Make

```bash
# Clone the repository
git clone https://github.com/Adityaaditya0/AMBA-APB3-UART-Controller-IP-in-pure-Verilog-with-16-deep-FIFOs-16x-oversampling-testbench..git
cd AMBA-APB3-UART-Controller-IP-in-pure-Verilog-with-16-deep-FIFOs-16x-oversampling-testbench.

# Compile & run the self-checking testbench
make

# View waveforms (after simulation completes)
make wave

# Clean generated artifacts
make clean
```

### Quick Start — Using Shell Script

```bash
# From the repository root
bash sim/run_sim.sh
```

### Quick Start — Manual Commands

```bash
# Compile all RTL + testbench
iverilog -Wall -g2012 -Irtl -o sim/uart_apb_top.vvp \
    rtl/baud_gen.v rtl/sync_fifo.v rtl/uart_tx.v rtl/uart_rx.v \
    rtl/apb_reg_if.v rtl/uart_apb_top.sv tb/tb_uart_apb_top.sv

# Run simulation
cd sim && vvp uart_apb_top.vvp

# View waveform
gtkwave uart_apb_top.vcd
```

---

## Verification

The self-checking testbench `tb_uart_apb_top` runs **15 automated checks across 5 test scenarios**, printing `[PASS]` / `[FAIL]` for each and a final scoreboard summary.

### Test Scenarios

| # | Test | Checks | Description |
|---|------|--------|-------------|
| 1 | **Register Access & Defaults** | 3 | Verifies BAUD_REG reset default (27), read-back after write (2), and CTRL_REG full bit-field write (5'b11111) |
| 2 | **Loopback Transfer & IRQ** | 4 | Sends 0xA5 via internal loopback, verifies IRQ assertion on RX data arrival, correct read-back, and IRQ de-assertion after FIFO drain |
| 3 | **16-Byte Burst Loopback** | 2 + 16 inline | Pre-loads 16 bytes into TX FIFO (checks `tx_fifo_full`), enables TX, waits for `rx_fifo_full`, verifies all 16 bytes in FIFO order |
| 4 | **Overrun Error & Clear-on-Read** | 2 | Fills RX FIFO with 16 external bytes, sends a 17th to trigger overrun, verifies `STAT_REG[6]` is set then cleared on second read |
| 5 | **Framing Error Injection** | 4 | Sends a byte with stop bit = 0, verifies `STAT_REG[5]` framing error sticky, confirms corrupted byte discarded (`rx_fifo_empty`), and CoR clear |

### Expected Output

```
--- TEST 1: Register Access & Defaults ---
[PASS] Default BAUD_REG == 27 | Got: 0x0000001b
[PASS] Updated BAUD_REG == 2 | Got: 0x00000002
[PASS] CTRL_REG == 5'b11111 (Loopback + IRQ) | Got: 0x0000001f

--- TEST 2: Loopback Transfer & Interrupt ---
[PASS] IRQ initially low | Got: 0x00000000
[PASS] IRQ asserted after byte received | Got: 0x00000001
[PASS] Received loopback byte == 0xA5 | Got: 0x000000a5
[PASS] IRQ cleared after RX FIFO emptied | Got: 0x00000000

--- TEST 3: 16-Byte Burst Loopback ---
[PASS] STATUS_REG[0] tx_fifo_full == 1 after 16 writes | Got: 0x00000001
[PASS] STATUS_REG[2] rx_fifo_full == 1 | Got: 0x00000001
[PASS] All 16 burst bytes verified in FIFO order

--- TEST 4: Overrun Error & Clear-on-Read ---
[PASS] STATUS_REG[6] overrun_err_sticky == 1 | Got: 0x00000001
[PASS] STATUS_REG[6] cleared to 0 after read | Got: 0x00000000

--- TEST 5: Framing Error Injection ---
[PASS] STATUS_REG[5] framing_err_sticky == 1 | Got: 0x00000001
[PASS] Corrupted byte discarded (rx_fifo_empty == 1) | Got: 0x00000001
[PASS] STATUS_REG[5] cleared to 0 after read | Got: 0x00000000

=============================================
  VERIFICATION COMPLETE: 15 PASSED, 0 FAILED
=============================================
```

---

## Customization

| Parameter | Location | Default | Description |
|-----------|----------|---------|-------------|
| `FIFO_DEPTH` | `uart_apb_top` | 16 | TX and RX FIFO depth (must be power of 2) |
| `DIV_WIDTH` | `baud_gen` | 16 | Baud divisor counter width |
| `baud_div` reset | `apb_reg_if` | 27 | Default baud divisor (change for different `pclk` frequencies) |

---

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/my-feature`)
3. Commit your changes (`git commit -am 'Add my feature'`)
4. Push to the branch (`git push origin feature/my-feature`)
5. Open a Pull Request

---

## License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

---

## Author

**Aditya** — [aditya8073e@gmail.com](mailto:aditya8073e@gmail.com)
