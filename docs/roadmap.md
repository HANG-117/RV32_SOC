# 迁移路线（从 ../mycpu 迁移）

| 步骤 | 内容 | 验收 | 状态 |
|---|---|---|---|
| 0 | 项目框架：目录、构建系统、总线协议、仿真 SoC | `make lint`、`make sim`、`make sw` 通过 | ✅ |
| 1 | 迁移核心 RTL：删除综合属性、SCRC16、DCache/ICache、调试 MMIO | `make lint` 0 警告 | ✅ |
| 2 | `if_stage` / `mem_stage` 改为真正的 valid/ready 总线握手 | 全部测试在 0/1/3/随机延迟下通过 | ✅ |
| 3 | 迁移并重命名裸机 C 测试（19 项）与 CSR/CLINT 定向测试（9 项） | `make test` 28/28 通过 | ✅ |
| 4 | 接入 Spike 差分测试（`sim/csrc/difftest.cpp`） | 全部 C / CSR 测试默认开差分并通过 | ✅ |
| 4b | 导入 riscv-tests（`scripts/import_riscv_tests.py`，产物放 `tests/isa/`） | `rv32ui` / `rv32um` 通过 | ⬜ |
| 5 | 迁移 RT-Thread Nano、CoreMark | RT-Thread 启动，CoreMark 输出分数 | ✅ |
| 6 | 接入 AXI4-Lite 总线与 ICache / DCache | `make lint` 0 警告；34 项测试在 0/1/3/随机延迟及 `NO_CACHE=1` 下通过 | ✅ |
| 7 | 完善文档、AGENTS.md | 文档中的命令都能直接运行 | ⬜ |

## AXI4-Lite + Cache（步骤 6）

只做 AXI4-Lite，不实现 AXI4 的突发 / ID / LAST，行填充由多次单拍读完成。

| 新增 | 作用 |
|---|---|
| `rtl/pkg/axi_pkg.sv` | AXI4-Lite 五通道结构体与响应编码 |
| `rtl/bus/axi_lite_xbar.sv` | 2 主 2 从互联，轮询仲裁，内建 DECERR 默认从设备 |
| `rtl/bus/axi2bus.sv` | AXI4-Lite 从 → `bus_pkg` 主，外设桥 |
| `rtl/cache/icache.sv` | 4 KB 直接映射取指缓存，含写侦听作废 |
| `rtl/cache/dcache.sv` | 4 KB 直接映射数据缓存，写直达 + 写不分配 |
| `sim/tb/axi_lite_ram.sv` | DPI 内存的 AXI4-Lite 从设备，取代 `sim_mem_port` |
| `tests/programs/mem_04..06_*.c` | cache 组织、I/D 一致性、总线错误定向测试 |

核心 RTL 未改动：cache 夹在 `bus_pkg` 总线和 AXI 之间，`if_stage` / `mem_stage` 不感知 AXI。
细节见 [AXI4-Lite 总线](axi_lite.md) 与 [Cache](cache.md)。

已知边界：`fence.i` 仍是空操作，前端推测取指可能早于更老的 store，因此不支持自修改代码。

## 迁移时删除的内容

- 所有 FPGA / Vivado 相关：`fpga_build/`、`(* ram_style *)` 等综合属性、板级顶层、IP 核
- 板级外设：LED / SEG / SW / KEY / CNT / twin_controller / board_uart_probe
- 官方 v2 数据集、shadow MMIO、`coe/` 目录
- 原 DCache / ICache、IROM/BRAM 模型（已在 AXI4-Lite 上重做，见步骤 6）
- 自定义指令 SCRC16
- 日志、时序报告、统计数据、比赛 PDF

## 测试重命名对照

| 原文件 | 新名称 |
|---|---|
| `tests/src/branch.c` | `tests/programs/ctrl_01_branch.c` |
| `tests/src/pipeline.c` | `tests/programs/ctrl_02_pipeline_hazard.c` |
| `tests/src/divtest.c` | `tests/programs/arith_01_muldiv.c` |
| `tests/src/bitfield.c` | `tests/programs/arith_02_bitfield.c` |
| `tests/src/floatemu.c` | `tests/programs/arith_03_softfloat.c` |
| `tests/src/prime.c` | `tests/programs/arith_04_prime.c` |
| `tests/src/memcpy_bench.c` | `tests/programs/mem_01_memcpy.c` |
| `tests/src/memmove.c` | `tests/programs/mem_02_memmove.c` |
| `tests/src/memstress.c` | `tests/programs/mem_03_stress.c` |
| `tests/src/sort.c` | `tests/programs/algo_01_sort.c` |
| `tests/src/matmul.c` | `tests/programs/algo_02_matmul.c` |
| `tests/src/mat_trans.c` | `tests/programs/algo_03_mat_transpose.c` |
| `tests/src/hashtable.c` | `tests/programs/algo_04_hashtable.c` |
| `tests/src/linkedlist.c` | `tests/programs/algo_05_linkedlist.c` |
| `tests/src/graph.c` | `tests/programs/algo_06_graph.c` |
| `tests/src/ringbuf.c` | `tests/programs/algo_07_ringbuf.c` |
| `tests/src/scrc16.c` | `tests/programs/algo_08_crc16.c`（纯软件实现） |
| `tests/src/main.c` | `tests/programs/ctrl_03_trap_ecall.c` |
| `csr_test/tests/t01..t09_*.S` | `tests/directed/csr/csr_01..csr_09_*.S` |
| `regression/suites/coremark_port` | `tests/bench/coremark/` |
| `mycpu_rtthread_nano/` | `sw/rtthread_nano/` |
