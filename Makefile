# ==============================================================================
# Makefile — AMBA APB3 UART Controller IP
# One-command compile + simulate using Icarus Verilog
# ==============================================================================

# Tool configuration
IVERILOG  = iverilog
VVP       = vvp
GTKWAVE   = gtkwave

# Source files
RTL_DIR   = rtl
TB_DIR    = tb

RTL_SRC   = $(RTL_DIR)/baud_gen.v     \
            $(RTL_DIR)/sync_fifo.v    \
            $(RTL_DIR)/uart_tx.v      \
            $(RTL_DIR)/uart_rx.v      \
            $(RTL_DIR)/apb_reg_if.v   \
            $(RTL_DIR)/uart_apb_top.sv

TB_SRC    = $(TB_DIR)/tb_uart_apb_top.sv

# Output products
SIM_OUT   = sim/uart_apb_top.vvp
VCD_FILE  = sim/uart_apb_top.vcd

# Compiler flags
IVFLAGS   = -Wall -g2012 -I$(RTL_DIR)

# ==============================================================================
# Targets
# ==============================================================================

.PHONY: all sim wave clean help

## all  : Compile and run the self-checking testbench (default)
all: sim

## sim  : Compile RTL + TB with iverilog, then run with vvp
sim: $(SIM_OUT)
	@echo "============================================="
	@echo " Running simulation..."
	@echo "============================================="
	cd sim && $(VVP) $(notdir $(SIM_OUT))

$(SIM_OUT): $(RTL_SRC) $(TB_SRC) | sim_dir
	$(IVERILOG) $(IVFLAGS) -o $@ $(RTL_SRC) $(TB_SRC)

sim_dir:
	@mkdir -p sim

## wave : Open the VCD waveform dump in GTKWave
wave: $(VCD_FILE)
	$(GTKWAVE) $(VCD_FILE) &

## clean: Remove all generated simulation artifacts
clean:
	rm -f sim/*.vvp sim/*.vcd sim/*.log
	rm -f *.vcd *.vvp a.out

## help : Show available targets
help:
	@echo ""
	@echo "  AMBA APB3 UART Controller — Simulation Makefile"
	@echo "  ================================================"
	@echo ""
	@echo "  make          — Compile and run simulation (default)"
	@echo "  make sim      — Compile and run simulation"
	@echo "  make wave     — Open VCD waveform in GTKWave"
	@echo "  make clean    — Remove generated artifacts"
	@echo "  make help     — Show this help message"
	@echo ""
