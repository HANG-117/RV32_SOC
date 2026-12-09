# 测试规范

## 分类与命名

规则：`<前缀>_<两位编号>_<名称>`，同一前缀内按编号排序。

| 目录 | 内容 | 命名示例 |
|---|---|---|
| `tests/isa/` | riscv-tests，通过脚本导入 | 沿用官方名字 `rv32ui-p-add`、`rv32um-p-mul` |
| `tests/directed/csr/` | CSR / 异常 / 中断定向测试（汇编） | `csr_01_mscratch_rw.S` |
| `tests/programs/` | C 测试程序 | `ctrl_01_branch.c`、`algo_01_sort.c` |
| `tests/bench/` | 基准测试 | `coremark/` |
| `tests/os/` | 操作系统相关 | `rtthread_smoke`、`rtthread_coremark` |
| `sim/unit/` | 模块级 testbench | `tb_<模块名>.sv` |

`tests/programs` 的前缀：

| 前缀 | 关注点 |
|---|---|
| `smoke_` | 最基本的启动和输出 |
| `ctrl_` | 分支、跳转、流水线冒险 |
| `arith_` | 乘除法、位运算、整数运算 |
| `mem_` | 访存、字节/半字、memcpy 类 |
| `algo_` | 综合算法程序 |

## 程序约定

- 所有裸机程序使用 `sw/common` 的 `crt0.S`、`link.ld`、`simlib`。
- `main` 返回 0 表示 PASS，非 0 表示 FAIL；也可以直接调 `_exit(code)`。
- 用 `CHECK(cond)` 做断言，失败时打印位置并以退出码 1 结束。
- 出现意外异常时，`crt0.S` 的异常入口以 `0x100 | mcause` 退出。

## 仿真器退出码

| 退出码 | 含义 |
|---|---|
| 0 | PASS |
| 1 | 程序报告 FAIL |
| 2 | 超时（达到 `MAX_CYCLES`） |
| 3 | 仿真环境错误（ELF 加载失败等） |

## 回归要求

每次修改核心后，全部测试要在以下内存延迟下通过：

```bash
make test MEM_LATENCY=0
make test MEM_LATENCY=1
make test MEM_LATENCY=3
make test MEM_LATENCY_RAND=4
```
