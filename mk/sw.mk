# ==============================================================================
# 裸机测试程序
# ==============================================================================
# tests/programs/<name>.c  ->  build/sw/<name>.elf（以及 .dump 反汇编）
# 每个程序都链接 sw/common 下的 crt0.S、simlib.c 和 link.ld。
# ==============================================================================

SW_OUT_DIR    := $(BUILD_DIR)/sw
COMMON_DIR    := $(SW_DIR)/common
COMMON_SRCS   := $(COMMON_DIR)/crt0.S $(COMMON_DIR)/simlib.c
COMMON_HDRS   := $(wildcard $(COMMON_DIR)/*.h)
LINK_SCRIPT   := $(COMMON_DIR)/link.ld

RV_CFLAGS  := -march=$(RV_ARCH) -mabi=$(RV_ABI) -O2 -g -Wall -Wextra
RV_CFLAGS  += -ffreestanding -fno-builtin -nostdlib -nostartfiles
RV_CFLAGS  += -I$(COMMON_DIR)
RV_LDFLAGS := -T$(LINK_SCRIPT) -Wl,--gc-sections -lgcc

PROGRAM_SRCS := $(sort $(wildcard $(TESTS_DIR)/programs/*.c))
PROGRAMS     := $(basename $(notdir $(PROGRAM_SRCS)))
PROGRAM_ELFS := $(addprefix $(SW_OUT_DIR)/,$(addsuffix .elf,$(PROGRAMS)))

.PHONY: sw sw-list

sw: $(PROGRAM_ELFS)

sw-list:
	@printf '%s\n' $(PROGRAMS)

$(SW_OUT_DIR)/%.elf: $(TESTS_DIR)/programs/%.c $(COMMON_SRCS) $(COMMON_HDRS) $(LINK_SCRIPT)
	@mkdir -p $(dir $@)
	$(RV_CC) $(RV_CFLAGS) $(COMMON_SRCS) $< $(RV_LDFLAGS) -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)
