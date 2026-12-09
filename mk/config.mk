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

# Spike（差分测试，迁移第 2 步接入）
SPIKE_PREFIX ?= /opt/homebrew

# ------------------------------------------------------------------ ISA
RV_ARCH := rv32im_zicsr
RV_ABI  := ilp32

# ------------------------------------------------------------------ 运行参数
MAX_CYCLES       ?= 10000000
MEM_LATENCY      ?= 0
MEM_LATENCY_RAND ?= 0
COMMIT_LOG       ?= 0
WAVE             ?= 0
TRACE            ?= 0
