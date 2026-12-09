# ==============================================================================
# Verilator 仿真器
# ==============================================================================

SIM_OBJ_DIR := $(BUILD_DIR)/sim
SIM_BIN     := $(SIM_OBJ_DIR)/Vsim_top
SIM_TOP     := sim_top

# 包必须最先编译
RTL_PKGS    := $(RTL_DIR)/pkg/bus_pkg.sv \
               $(RTL_DIR)/pkg/soc_pkg.sv \
               $(RTL_DIR)/pkg/cpu_csr_pkg.sv \
               $(RTL_DIR)/pkg/cpu_if_pkg.sv \
               $(RTL_DIR)/pkg/cpu_id_pkg.sv \
               $(RTL_DIR)/pkg/cpu_ex_pkg.sv \
               $(RTL_DIR)/pkg/cpu_mem_pkg.sv
RTL_HDRS    := $(wildcard $(RTL_DIR)/pkg/*.svh)
RTL_SRCS    := $(RTL_PKGS) \
               $(sort $(wildcard $(RTL_DIR)/core/*.sv)) \
               $(sort $(wildcard $(RTL_DIR)/bus/*.sv)) \
               $(sort $(wildcard $(RTL_DIR)/periph/*.sv))
TB_SRCS     := $(sort $(wildcard $(SIM_DIR)/tb/*.sv))
CSRCS       := $(sort $(wildcard $(SIM_DIR)/csrc/*.cpp))
CHDRS       := $(wildcard $(SIM_DIR)/csrc/*.h)

VFLAGS  := --cc --exe --build -j 0
VFLAGS  += --top-module $(SIM_TOP)
VFLAGS  += --Mdir $(SIM_OBJ_DIR)
VFLAGS  += -Wall -Wno-DECLFILENAME -I$(RTL_DIR)/pkg
VFLAGS  += --assert --x-assign unique --x-initial unique
VFLAGS  += -CFLAGS "-std=c++17 -O2 -I$(SIM_DIR)/csrc"
ifeq ($(TRACE),1)
VFLAGS  += --trace
endif

# 编译选项变化时强制重新编译
SIM_STAMP := $(SIM_OBJ_DIR)/.trace_$(TRACE)

.PHONY: sim lint

sim: $(SIM_BIN)

$(SIM_STAMP):
	@mkdir -p $(SIM_OBJ_DIR)
	@rm -f $(SIM_OBJ_DIR)/.trace_*
	@touch $@

$(SIM_BIN): $(RTL_SRCS) $(RTL_HDRS) $(TB_SRCS) $(CSRCS) $(CHDRS) $(SIM_STAMP)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS) $(CSRCS) -o Vsim_top

lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME -I$(RTL_DIR)/pkg --top-module $(SIM_TOP) $(RTL_SRCS) $(TB_SRCS)

# ------------------------------------------------------------------ 运行
SIM_ARGS := +max_cycles=$(MAX_CYCLES) +mem_latency=$(MEM_LATENCY) +mem_latency_rand=$(MEM_LATENCY_RAND)
ifeq ($(COMMIT_LOG),1)
SIM_ARGS += +commit_log
endif
ifeq ($(WAVE),1)
SIM_ARGS += +trace=$(BUILD_DIR)/wave/$(TEST).vcd
endif
