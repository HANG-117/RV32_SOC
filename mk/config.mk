# ------------------------------------------------------------------ 路径
ROOT_DIR   := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
BUILD_DIR  := $(ROOT_DIR)/build
RTL_DIR    := $(ROOT_DIR)/rtl
SIM_DIR    := $(ROOT_DIR)/sim
SW_DIR     := $(ROOT_DIR)/sw
TESTS_DIR  := $(ROOT_DIR)/tests

# ------------------------------------------------------------------ 工具链
VERILATOR    ?= verilator
RISCV_PREFIX ?= riscv64-unknown-elf-
RV_CC        := $(RISCV_PREFIX)gcc
RV_OBJDUMP   := $(RISCV_PREFIX)objdump
RV_OBJCOPY   := $(RISCV_PREFIX)objcopy

# Spike 差分测试库（自动检测 Homebrew 或 /usr/local）
ifneq ($(wildcard /opt/homebrew/include/riscv/sim.h),)
SPIKE_PREFIX ?= /opt/homebrew
else
SPIKE_PREFIX ?= /usr/local
endif

ifneq ($(wildcard $(SPIKE_PREFIX)/include/riscv/sim.h),)
ENABLE_SPIKE ?= 1
else
ENABLE_SPIKE ?= 0
endif

# ------------------------------------------------------------------ ISA
RV_ARCH := rv32im_zicsr
RV_ABI  := ilp32

# ------------------------------------------------------------------ 运行参数
DIFFTEST         ?= $(ENABLE_SPIKE)
MAX_CYCLES       ?= 30000000
MEM_LATENCY      ?= 0
MEM_LATENCY_RAND ?= 0
COMMIT_LOG       ?= 0
WAVE             ?= 0
TRACE            ?= 0
NO_CACHE         ?= 0
