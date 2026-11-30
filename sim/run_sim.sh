#!/usr/bin/env bash
# ==============================================================================
# run_sim.sh — AMBA APB3 UART Controller IP
# One-command compile + run using Icarus Verilog
# Usage: cd <repo_root> && bash sim/run_sim.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

RTL_DIR="$REPO_ROOT/rtl"
TB_DIR="$REPO_ROOT/tb"
SIM_DIR="$REPO_ROOT/sim"

RTL_FILES=(
    "$RTL_DIR/baud_gen.v"
    "$RTL_DIR/sync_fifo.v"
    "$RTL_DIR/uart_tx.v"
    "$RTL_DIR/uart_rx.v"
    "$RTL_DIR/apb_reg_if.v"
    "$RTL_DIR/uart_apb_top.sv"
)

TB_FILES=(
    "$TB_DIR/tb_uart_apb_top.sv"
)

OUT_VVP="$SIM_DIR/uart_apb_top.vvp"

echo "============================================="
echo " AMBA APB3 UART Controller — Simulation"
echo "============================================="
echo ""

# Compile
echo "[1/2] Compiling with iverilog..."
iverilog -Wall -g2012 -I"$RTL_DIR" -o "$OUT_VVP" "${RTL_FILES[@]}" "${TB_FILES[@]}"
echo "      Compiled -> $OUT_VVP"
echo ""

# Simulate
echo "[2/2] Running simulation with vvp..."
echo ""
cd "$SIM_DIR" && vvp "$(basename "$OUT_VVP")"

echo ""
echo "============================================="
echo " Simulation complete."
echo " VCD waveform: $SIM_DIR/uart_apb_top.vcd"
echo " Open with:    gtkwave $SIM_DIR/uart_apb_top.vcd"
echo "============================================="
