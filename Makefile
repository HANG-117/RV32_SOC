# ==============================================================================
# rv32_soc —— RV32IM_Zicsr 六级流水线 CPU 仿真项目
# ==============================================================================
# 常用命令见 `make help`。具体规则拆分在 mk/ 目录：
#   mk/config.mk   工具链、路径、公共参数
#   mk/sim.mk      Verilator 仿真器编译、lint、运行
#   mk/sw.mk       裸机测试程序编译
#   mk/test.mk     回归测试
# ==============================================================================

.DEFAULT_GOAL := help

include mk/config.mk
include mk/sim.mk
include mk/sw.mk
include mk/test.mk

.PHONY: help clean

help:
	@echo "rv32_soc 常用命令"
	@echo ""
	@echo "  仿真器"
	@echo "    make sim                        编译 Verilator 仿真器（TRACE=1 支持波形）"
	@echo "    make lint                       Verilator lint 检查全部 RTL"
	@echo ""
	@echo "  软件"
	@echo "    make sw                         编译 tests/programs 下全部程序"
	@echo "    make sw-list                    列出可运行的程序"
	@echo ""
	@echo "  运行"
	@echo "    make run TEST=smoke_00_hello    运行一个程序"
	@echo "    make test                       运行全部回归测试"
	@echo ""
	@echo "  常用参数"
	@echo "    MAX_CYCLES=N                    最大仿真周期（默认 $(MAX_CYCLES)）"
	@echo "    MEM_LATENCY=N                   内存固定延迟"
	@echo "    MEM_LATENCY_RAND=N              内存随机延迟 [0, N]"
	@echo "    COMMIT_LOG=1                    打印每条提交指令"
	@echo "    WAVE=1                          输出波形到 build/wave/<TEST>.vcd（需 TRACE=1 编译）"
	@echo ""
	@echo "  清理"
	@echo "    make clean                      删除 build/"

clean:
	rm -rf $(BUILD_DIR)
