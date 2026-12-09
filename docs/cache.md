# ICache / DCache

[icache.sv](../rtl/cache/icache.sv) 和 [dcache.sv](../rtl/cache/dcache.sv) 结构相同，都夹在核心的 `bus_pkg` 总线和 AXI4-Lite 互联之间：

```text
core ──bus_pkg(req/rsp)──> cache ──AXI4-Lite──> axi_lite_xbar
```

核心不需要任何改动，`if_stage` / `mem_stage` 看到的仍然是原来那套 valid/ready 协议。

## 组织

| 项 | 值 |
|---|---|
| 结构 | 直接映射 |
| 容量 | `NUM_LINES` × `LINE_WORDS` × 4 B，默认 256 × 4 = 4 KB |
| 行大小 | 16 B（4 字） |
| 地址划分 | `tag = addr[31:12]`，`index = addr[11:4]`，`word = addr[3:2]` |
| 可缓存范围 | `[CACHE_BASE, CACHE_BASE+CACHE_SIZE)`，默认 RAM `0x8000_0000` / 256 MB |
| 替换 | 直接映射，无需替换算法 |

`valid` 用可复位触发器，`tag` / `data` 不复位、保持异步读形式，便于以后映射到 LUTRAM。

**只有 RAM 会被缓存。** 外设窗口和未映射地址一律走单拍旁路，读写都不分配行，因此 MMIO 的读清、写触发等副作用语义天然保持不变。

## 读路径

- **命中**：请求在 T 拍握手，T+1 拍给出 `rsp_valid`。协议禁止请求与响应同拍组合直通，所以命中延迟固定 1 拍。
- **缺失**：从**关键字开始按字回绕**，做 `LINE_WORDS` 次 AXI4-Lite 单拍读（AXI4-Lite 没有突发，行填充只能这样拆）。关键字的数据先锁存，但**整行返回后**才置 `valid` 并响应 CPU，不做提前重启。
- **旁路**（非 RAM 地址或 `bypass_i`）：一次单拍读，直接响应，不占行。
- **错误**：`RRESP != OKAY` 时立即放弃填充，向 CPU 报 `err=1`，错误数据不会留在行里。

`mem_latency=0` 时一次单拍读是 2 拍（AR 握手 + R 响应），所以一次缺失填充约 8 拍，之后同行内的 3 个字都是 1 拍命中。

## 写路径（DCache）

写策略是 **写直达 + 写不分配**（write-through, no-write-allocate）：

1. 写请求一律发到 AXI 写通道，`AWVALID` 和 `WVALID` 同拍拉高，两者按各自的 READY 独立握手。
2. 等 `B` 响应。`BRESP != OKAY` → 报 `err`，行内容不变。
3. **写命中**：B 成功后按 `wstrb` 把新数据合并进行内对应的字，cache 与存储保持一致。
4. **写缺失**：只写存储，不分配行（避免为了写一个字节先读整行）。

选写直达的理由：MMIO 语义天然正确、没有脏行回写状态机、也不需要为回写额外占用 AXI 写通道。代价是每次写都要上总线。

## I / D 一致性

RAM 是统一内存，代码和数据共用一块存储，所以 DCache 写完之后 ICache 里的旧指令必须失效。

- DCache 在**写完成**（`B` 握手且 OKAY）时输出一拍 `snoop_valid_o` / `snoop_addr_o`。
- ICache 收到后按 index 作废该行（不比较 tag，宁可多作废一行，代价只是一次重新填充）。
- 如果该行**正在填充**，置 `poison_q`，填充结束时不置 `valid`，避免把写之前读到的旧字缓存下来。
- 如果侦听和一次命中接受落在同一拍，这一拍强制按缺失处理。

侦听点选在 B 完成而不是写发出时，是为了保证此时存储已经更新：之后开始的填充一定读到新值，不存在"作废后立刻 refill 又读回旧数据"的竞态。

### 边界：自修改代码

上面这套机制保证的是"**store 完成之后发出的取指**一定看到新指令"。它不覆盖前端推测：分支预测器的 BTB 学会某个跳转目标后，会在更老的 store 还在流水线上时就推测取指目标地址，此时读到旧指令是可能的。

要彻底支持自修改代码，需要 `fence.i` 真正刷新前端。本核心把 `fence` / `fence.i` 解码为空操作，所以 **SMC 不在当前支持范围内**。`tests/programs/mem_05_smc.c` 因此把每次调用展开成独立调用点（每个调用点只执行一次，BTB 未训练），确定性地测两个 cache 之间的一致性，而不依赖推测窗口。

软件侧的常规约束照常成立：外设访问不缓存，`fence` 用于顺序保证的场景目前由单发射顺序流水线和单笔未完成传输天然满足。

## 旁路开关

```bash
make run TEST=xxx NO_CACHE=1     # 两个 cache 全部走单拍旁路
```

`sim_top` 里用 `initial cache_bypass = $test$plusargs("no_cache")` 实现，是运行时开关，不需要重新编译。旁路后行为等价于接 cache 之前的直连内存，用来区分"cache 的问题"和"总线 / 核心的问题"。

## 收益

`make test` 全部 34 项在 `MEM_LATENCY=0/1/3`、`MEM_LATENCY_RAND=4` 以及 `NO_CACHE=1` 下都通过。下面是同一 ELF、同一内存延迟下开关 cache 的周期数对比（`+mem_latency=3`）：

| 测试 | 旁路 cycles | 开 cache cycles | 加速 |
|---|---|---|---|
| `smoke_00_hello` | 1472 | 897 | 1.64× |
| `mem_01_memcpy` | 363086 | 113243 | 3.21× |
| `algo_02_matmul` | 44621 | 14250 | 3.13× |
| `arith_04_prime` | 51434 | 22633 | 2.27× |

内存延迟为 0 时 cache 依然有收益（`mem_01_memcpy` 193144 → 97365，`algo_02_matmul` 24209 → 12339），因为取指命中把每次访存的 2 拍压到 1 拍。

## 定向测试

| 测试 | 覆盖 |
|---|---|
| `mem_04_cache.c` | 顺序遍历触发填充、同 index 冲突换出、关键字优先、写命中的字节/半字合并、写不分配、UART 旁路与 RAM 混合访问 |
| `mem_05_smc.c` | 改写已取指的代码后重新执行（写缺失 / 写命中两条路径） |
| `mem_06_bus_fault.c` | SLVERR / DECERR → mcause 5/7 + mtval，以及出错后 cache 仍可正常使用 |

> 写 C 定向测试时注意：开差分测试的程序不能读 CLINT 的 `mtime` / `mtimecmp`，嵌入式 Spike 没有 CLINT 映射，会直接 trap。这类场景交给 `csr_07_clint_timer_irq`（以 `+no_difftest` 运行）覆盖。
