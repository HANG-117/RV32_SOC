# RV32_SOC

RV32IM_Zicsr 六级流水线 CPU 的纯软件仿真项目（Verilator + Spike 差分测试）。
核心通过 valid/ready 取指总线和数据总线访问 SoC，两条总线各接一个 cache，再汇入 AXI4-Lite 互联。

> 当前状态：六级流水线核心（RV32IM_Zicsr + 分支预测）已迁入并完成 `ibus` / `dbus` valid/ready 握手改造；
> SoC 侧已接入 **AXI4-Lite** 互联与 4 KB ICache / DCache（不实现 AXI4 突发）。
> 34 项测试（裸机 C + CSR/CLINT 定向 + CoreMark + RT-Thread）在固定 / 随机内存延迟以及 cache 全旁路下全部通过。
> 后续进度见 [docs/roadmap.md](docs/roadmap.md)。

## 依赖

| 工具 | 用途 |
|---|---|
| Verilator ≥ 5.0 | RTL 仿真 |
| riscv64-unknown-elf-gcc | 编译测试程序（`-march=rv32im_zicsr -mabi=ilp32`） |
| Spike | 差分测试参考模型 |
| Python 3 | 回归脚本 |

## 快速开始

```bash
make help                              # 查看全部命令
make sim                               # 编译仿真器
make run TEST=smoke_00_hello           # 运行一个程序
make run TEST=xxx MEM_LATENCY_RAND=3   # 内存随机延迟，测试流水线 stall
make run TEST=xxx NO_CACHE=1           # 旁路 ICache / DCache，对比 cache 收益
make test                              # 回归测试
```

## 目录结构

```text
rtl/            可综合 RTL
  pkg/            bus_pkg（核心侧总线）、axi_pkg（AXI4-Lite）、soc_pkg（地址映射）
  core/           rv32_core 及流水线各模块
  cache/          icache、dcache（CPU 侧 bus_pkg，存储侧 AXI4-Lite）
  bus/            axi_lite_xbar（互联）、axi2bus（外设桥）、bus_decoder
  periph/         clint
sim/            仿真环境（不可综合）
  tb/             sim_top、axi_lite_ram、UART 模型、仿真控制
  csrc/           C++ 主程序、内存、ELF 加载、UART、差分测试
  unit/           模块级 testbench
sw/
  common/         crt0.S、link.ld、platform.h、simlib
  rtthread_nano/  RT-Thread Nano 移植
tests/
  isa/            riscv-tests（rv32ui / rv32um / rv32mi）
  directed/csr/   CSR / 异常 / 中断定向测试
  programs/       C 测试程序
  bench/          CoreMark 等基准
  os/             RT-Thread 相关测试
scripts/        回归、统计、辅助脚本
docs/           设计文档
mk/             Makefile 子模块
build/          所有生成产物（不提交）
```

## 文档

- [内存映射](docs/memory_map.md)
- [总线协议](docs/bus_protocol.md)
- [AXI4-Lite 总线](docs/axi_lite.md)
- [Cache](docs/cache.md)
- [测试规范](docs/testing.md)
- [迁移路线](docs/roadmap.md)
