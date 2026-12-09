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

ALL_TESTS    := $(CSR_TESTS) $(PROGRAMS)
ALL_ELFS     := $(addprefix $(SW_OUT_DIR)/,$(addsuffix .elf,$(ALL_TESTS)))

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
