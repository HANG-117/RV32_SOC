# ==============================================================================
# RT-Thread Nano 镜像构建与交互 Shell
# ==============================================================================

RTT_DIR        := $(SW_DIR)/rtthread_nano
RTT_LINKER     := $(RTT_DIR)/linker.ld

RTT_BASE_SRCS  := \
	$(RTT_DIR)/arch/startup.S \
	$(RTT_DIR)/arch/trap_entry.S \
	$(RTT_DIR)/arch/cpuport.c \
	$(RTT_DIR)/arch/context_gcc.S \
	$(RTT_DIR)/bsp/board.c \
	$(RTT_DIR)/bsp/tick.c \
	$(RTT_DIR)/bsp/uart_console.c \
	$(RTT_DIR)/kernel/src/clock.c \
	$(RTT_DIR)/kernel/src/components.c \
	$(RTT_DIR)/kernel/src/cpu.c \
	$(RTT_DIR)/kernel/src/idle.c \
	$(RTT_DIR)/kernel/src/ipc.c \
	$(RTT_DIR)/kernel/src/irq.c \
	$(RTT_DIR)/kernel/src/kservice.c \
	$(RTT_DIR)/kernel/src/mem.c \
	$(RTT_DIR)/kernel/src/mempool.c \
	$(RTT_DIR)/kernel/src/object.c \
	$(RTT_DIR)/kernel/src/scheduler.c \
	$(RTT_DIR)/kernel/src/slab.c \
	$(RTT_DIR)/kernel/src/thread.c \
	$(RTT_DIR)/kernel/src/timer.c

RTT_FINSH_SRCS := \
	$(RTT_DIR)/compat/libc_compat.c \
	$(RTT_DIR)/components/finsh/shell.c \
	$(RTT_DIR)/components/finsh/msh.c \
	$(RTT_DIR)/components/finsh/cmd_small.c

RTT_CM_APP_DIR := $(TESTS_DIR)/os/rtthread_coremark
RTT_CM_SRCS    := \
	$(RTT_CM_APP_DIR)/rtt_core_portme.c \
	$(RTT_CM_APP_DIR)/rtthread_coremark_app.c \
	$(COREMARK_DIR)/core_list_join.c \
	$(COREMARK_DIR)/core_matrix.c \
	$(COREMARK_DIR)/core_state.c \
	$(COREMARK_DIR)/core_util.c

RTT_CFLAGS     := -march=$(RV_ARCH) -mabi=$(RV_ABI) -mcmodel=medany -O2 -g \
                  -ffunction-sections -fdata-sections -fno-builtin -fno-common -w \
                  -D__riscv_xlen=32 \
                  -I$(RTT_DIR) -I$(RTT_DIR)/kernel/include -I$(RTT_DIR)/arch \
                  -I$(RTT_DIR)/bsp -I$(COMMON_DIR)
RTT_LDFLAGS    := -mcmodel=medany -nostdlib -T$(RTT_LINKER) \
                  -Wl,--gc-sections -Wl,--no-warn-rwx-segments -lgcc

RTT_HDRS       := $(wildcard $(RTT_DIR)/*.h $(RTT_DIR)/arch/*.h $(RTT_DIR)/bsp/*.h $(RTT_DIR)/kernel/include/*.h)

$(SW_OUT_DIR)/rtthread_smoke.elf: $(TESTS_DIR)/os/rtthread_smoke.c $(RTT_BASE_SRCS) $(RTT_HDRS) $(COMMON_HDRS) $(RTT_LINKER)
	@mkdir -p $(dir $@)
	$(RV_CC) $(RTT_CFLAGS) $(RTT_BASE_SRCS) $< $(RTT_LDFLAGS) -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)

$(SW_OUT_DIR)/rtthread_coremark.elf: $(RTT_CM_SRCS) $(RTT_FINSH_SRCS) $(RTT_BASE_SRCS) $(RTT_HDRS) $(COMMON_HDRS) $(RTT_LINKER)
	@mkdir -p $(dir $@)
	$(RV_CC) $(RTT_CFLAGS) -DRTTHREAD_APP_COREMARK=1 \
	    -DTOTAL_DATA_SIZE=2000 -DVALIDATION_RUN=1 \
	    -DFINSH_DISABLE_DEFAULT_MSH_COMMANDS=1 \
	    -I$(RTT_CM_APP_DIR) -I$(COREMARK_DIR) \
	    -I$(RTT_DIR)/components/finsh -I$(RTT_DIR)/compat/include \
	    $(RTT_BASE_SRCS) $(RTT_FINSH_SRCS) $(RTT_CM_SRCS) $(RTT_LDFLAGS) -o $@
	$(RV_OBJDUMP) -d $@ > $(@:.elf=.dump)

.PHONY: rtos-shell

rtos-shell: $(SIM_BIN) $(SW_OUT_DIR)/rtthread_coremark.elf
	$(SIM_BIN) +elf=$(SW_OUT_DIR)/rtthread_coremark.elf +no_difftest +interactive +max_cycles=0
