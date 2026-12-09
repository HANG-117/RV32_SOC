# ==============================================================================
# 运行与回归
# ==============================================================================

TEST ?= smoke_00_hello

# 依赖异步定时器中断的测试无法与 Spike 在同一指令边界对齐，自动以 RTL-only 运行
ASYNC_IRQ_TESTS := csr_07_clint_timer_irq rtthread_smoke rtthread_coremark

# 非交互运行 rtthread_coremark 时自动向 MSH 注入命令并退出
UART_CMD_rtthread_coremark := +uart_cmd="coremark 10;exit"

.PHONY: run test

run: $(SIM_BIN) $(SW_OUT_DIR)/$(TEST).elf
	@mkdir -p $(BUILD_DIR)/wave
	$(SIM_BIN) +elf=$(SW_OUT_DIR)/$(TEST).elf $(SIM_ARGS) \
	    $(if $(filter $(TEST),$(ASYNC_IRQ_TESTS)),+no_difftest,) \
	    $(UART_CMD_$(TEST))

test: $(SIM_BIN) $(ALL_ELFS)
	@pass=0; fail=0; \
	for t in $(ALL_TESTS); do \
	    set --; \
	    case " $(ASYNC_IRQ_TESTS) " in *" $$t "*) set -- "$$@" +no_difftest ;; esac; \
	    if [ "$$t" = "rtthread_coremark" ]; then set -- "$$@" "+uart_cmd=coremark 10;exit"; fi; \
	    if $(SIM_BIN) +elf=$(SW_OUT_DIR)/$$t.elf $(SIM_ARGS) "$$@" > $(SW_OUT_DIR)/$$t.log 2>&1; then \
	        echo "  PASS  $$t"; pass=$$((pass+1)); \
	    else \
	        echo "  FAIL  $$t  (log: build/sw/$$t.log)"; fail=$$((fail+1)); \
	    fi; \
	done; \
	echo "passed $$pass, failed $$fail"; \
	[ $$fail -eq 0 ]
