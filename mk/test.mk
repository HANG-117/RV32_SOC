# ==============================================================================
# 运行与回归
# ==============================================================================

TEST ?= smoke_00_hello

.PHONY: run test

run: $(SIM_BIN) $(SW_OUT_DIR)/$(TEST).elf
	@mkdir -p $(BUILD_DIR)/wave
	$(SIM_BIN) +elf=$(SW_OUT_DIR)/$(TEST).elf $(SIM_ARGS)

# TODO(迁移第 4 步)：由 scripts/regression 统一调度 isa / directed / programs / bench / os
# 各套件，生成报告到 build/reports/。现在先顺序跑 tests/programs。
test: $(SIM_BIN) $(PROGRAM_ELFS)
	@pass=0; fail=0; \
	for t in $(PROGRAMS); do \
	    if $(SIM_BIN) +elf=$(SW_OUT_DIR)/$$t.elf $(SIM_ARGS) > $(SW_OUT_DIR)/$$t.log 2>&1; then \
	        echo "  PASS  $$t"; pass=$$((pass+1)); \
	    else \
	        echo "  FAIL  $$t  (log: build/sw/$$t.log)"; fail=$$((fail+1)); \
	    fi; \
	done; \
	echo "passed $$pass, failed $$fail"; \
	[ $$fail -eq 0 ]
