# ==============================================================================
# 裸机测试程序与定向汇编测试
# ==============================================================================
# tests/programs/<name>.c       -> build/sw/<name>.elf（链接 crt0.S + simlib.c）
# tests/directed/csr/<name>.S   -> build/sw/<name>.elf（自带 _start，共用 link.ld）
# ==============================================================================

SW_OUT_DIR    := $(BUILD_DIR)/sw
COMMON_DIR    := $(SW_DIR)/common
COMMON_SRCS   := $(COMMON_DIR)/crt0.S $(COMMON_DIR)/simlib.c
COMMON_HDRS   := $(wildcard $(COMMON_DIR)/*.h)
LINK_SCRIPT   := $(COMMON_DIR)/link.ld

RV_CFLAGS  := -march=$(RV_ARCH) -mabi=$(RV_ABI) -O2 -g -Wall -Wextra
RV_CFLAGS  += -ffreestanding -fno-builtin -nostdlib -nostartfiles
RV_CFLAGS  += -I$(COMMON_DIR)
RV_LDFLAGS := -T$(LINK_SCRIPT) -Wl,--gc-sections -Wl,--no-warn-rwx-segments -lgcc

PROGRAM_SRCS := $(sort $(wildcard $(TESTS_DIR)/programs/*.c))
PROGRAMS     := $(basename $(notdir $(PROGRAM_SRCS)))

CSR_SRCS     := $(sort $(wildcard $(TESTS_DIR)/directed/csr/*.S))
CSR_TESTS    := $(basename $(notdir $(CSR_SRCS)))

OS_TESTS     := rtthread_smoke rtthread_coremark
ALL_TESTS    := $(CSR_TESTS) $(PROGRAMS) coremark $(OS_TESTS)
ALL_ELFS     := $(addprefix $(SW_OUT_DIR)/,$(addsuffix .elf,$(ALL_TESTS)))

COREMARK_ITERATIONS ?= 10
COREMARK_DIR        := $(TESTS_DIR)/bench/coremark
COREMARK_SRCS       := $(addprefix $(COREMARK_DIR)/,core_list_join.c core_main.c core_matrix.c core_state.c core_util.c core_portme.c)
COREMARK_CFLAGS     := $(filter-out -Wall -Wextra,$(RV_CFLAGS)) -w -I$(COREMARK_DIR) \
                       -DTOTAL_DATA_SIZE=2000 -DVALIDATION_RUN=1 \
                       -DCOREMARK_ITERATIONS=$(COREMARK_ITERATIONS)

.PHONY: sw sw-list

sw: $(ALL_ELFS)

sw-list:
	@printf '%s\n' $(ALL_TESTS)

$(SW_OUT_DIR)/%.elf: $(TESTS_DIR)/programs/%.c $(COMMON_SRCS) $(COMMON_HDRS) $(LINK_SCRIPT)
	@mkdir -p $(dir $@)
	$(RV_CC) $(RV_CFLAGS) $(COMMON_SRCS) $< $(RV_LDFLAGS) -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)

$(SW_OUT_DIR)/%.elf: $(TESTS_DIR)/directed/csr/%.S $(COMMON_HDRS) $(LINK_SCRIPT)
	@mkdir -p $(dir $@)
	$(RV_CC) $(RV_CFLAGS) $< -T$(LINK_SCRIPT) -Wl,--no-warn-rwx-segments -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)

$(SW_OUT_DIR)/coremark.elf: $(COREMARK_SRCS) $(wildcard $(COREMARK_DIR)/*.h) $(COMMON_SRCS) $(COMMON_HDRS) $(LINK_SCRIPT)
	@mkdir -p $(dir $@)
	$(RV_CC) $(COREMARK_CFLAGS) $(COMMON_SRCS) $(COREMARK_SRCS) $(RV_LDFLAGS) -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)
