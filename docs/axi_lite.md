# AXI4-Lite 总线

定义在 [axi_pkg.sv](../rtl/pkg/axi_pkg.sv)。只实现 **AXI4-Lite**：每笔传输固定 1 拍，数据宽度等于总线宽度（32 位）。

不实现的部分：`AxLEN / AxSIZE / AxBURST / AxID / AxLOCK / AxCACHE / AxQOS / AxREGION`、`WLAST / RLAST`、窄传输、独占访问、乱序响应。cache 的行填充因此由多次单拍读完成，见 [Cache](cache.md)。

## 通道与信号

| 通道 | 信号 | 方向 | 说明 |
|---|---|---|---|
| AW | `awvalid` / `awready` | M→S / S→M | 写地址握手 |
| | `awaddr` | M→S | 字节地址，按字对齐 |
| | `awprot` | M→S | 恒为 `3'b000`，从设备忽略 |
| W | `wvalid` / `wready` | M→S / S→M | 写数据握手 |
| | `wdata` | M→S | 写数据 |
| | `wstrb` | M→S | 字节写使能 |
| B | `bvalid` / `bready` | S→M / M→S | 写响应握手 |
| | `bresp` | S→M | 写结果 |
| AR | `arvalid` / `arready` | M→S / S→M | 读地址握手 |
| | `araddr` / `arprot` | M→S | 同 AW |
| R | `rvalid` / `rready` | S→M / M→S | 读数据握手 |
| | `rdata` | S→M | 读数据（整字） |
| | `rresp` | S→M | 读结果 |

响应编码：

| 编码 | 名称 | 本项目含义 |
|---|---|---|
| `2'b00` | OKAY | 成功 |
| `2'b01` | EXOKAY | 不使用（无独占访问） |
| `2'b10` | SLVERR | 从设备内部错误：外设窗口里的地址空洞 |
| `2'b11` | DECERR | 地址未映射：互联译码未命中任何从设备 |

## 规则

1. `valid && ready` 的时钟沿完成握手；`valid` 拉高后握手前不能撤销，payload 不能变。
2. `valid` 不能依赖 `ready`，`ready` 可以依赖 `valid`。
3. 读通道和写通道相互独立，同一通道内响应按请求顺序返回。
4. B 响应必须在 AW 和 W 都握手之后才能给出。
5. 每个主设备每个通道最多一笔未完成传输，所以不需要 ID 就能把响应送回原主设备。

## 互联 `axi_lite_xbar`

[axi_lite_xbar.sv](../rtl/bus/axi_lite_xbar.sv)，参数化的 NM 主 × NS 从。`sim_top` 里实例化为 2 主 2 从：

| 端口 | 连接 |
|---|---|
| `m[0]` | icache（只读） |
| `m[1]` | dcache（读写） |
| `s[0]` | `axi_lite_ram`，RAM `0x8000_0000` / 256 MB |
| `s[1]` | `axi2bus`，IO 窗口 `0x0000_0000` / 512 MB |

行为：

- 地址译码 `(addr & ~(SIZE-1)) == BASE`，要求 `SIZE` 是 2 的幂、`BASE` 按 `SIZE` 对齐。
- 未命中任何从设备的地址交给内建的第 NS 个默认从设备，直接回 DECERR，不会挂死。
- 读写通道各自轮询（round-robin）仲裁，一个主设备可以同时在读和写。
- 授权发出后保持到该笔传输的 R / B 握手完成，避免响应错发给别的主设备。
- 每个从设备同一时刻只服务一笔读和一笔写。
- 写通道要求主设备同拍拉高 `AWVALID` 和 `WVALID` 才参与仲裁；本项目所有主设备都满足这一点，AW / W 仍按各自的 READY 独立握手。

> 实现注意：仲裁计算和 AR / R / AW / W / B 五个通道的选通必须写成各自独立的 `always_comb`。
> 合在一个块里时 Verilator 会把整块当成一个节点，与 `axi2bus` 中 `awready` 依赖 `wvalid`
> 的关系一起报 UNOPTFLAT 假组合环。

## 外设桥 `axi2bus`

[axi2bus.sv](../rtl/bus/axi2bus.sv)：AXI4-Lite 从设备 → `bus_pkg` 主设备。

- `AR` → `req(we=0)`，`rsp` → `R`；`AW + W` → `req(we=1)`，`rsp` → `B`。
- 要求 AW 和 W 同拍有效、同拍握手，避免维护半笔写的状态。
- 同一时刻只有一笔未完成传输（外设侧 `bus_decoder` 的限制），同拍读写冲突时写优先。
- `err=1` → SLVERR。

桥后面仍然是原来的 `bus_decoder` + `clint` / `sim_uart` / `sim_ctrl`，外设不需要改成 AXI 接口。

## 仿真内存 `axi_lite_ram`

[axi_lite_ram.sv](../sim/tb/axi_lite_ram.sv)：存储本体在 C++ 侧（`sim/csrc/memory.cpp`），通过 DPI 读写，和 ELF 加载、Spike 差分共用同一块内存。

- 读通道和写通道各有一笔未完成传输，可以同时进行。
- 请求握手后等 latency 个周期再给响应，latency=0 时下一拍响应，语义与原 `sim_mem_port` 一致：
  - `+mem_latency=N`：固定延迟 N
  - `+mem_latency_rand=N`：在 `[0, N]` 之间随机延迟
- 按 `wstrb` 做字节写。
- 地址超出内存范围时回 SLVERR。

## 错误路径

| 场景 | 从设备 | 响应 | 核心行为 |
|---|---|---|---|
| 访问 IO 窗口内的空洞（如 `0x0000_1000`） | `bus_decoder` → `err=1` | SLVERR | 取指 → instruction access fault（mcause=1）；访存 → load/store access fault（mcause=5/7） |
| 访问完全未映射的地址（如 `0x2000_0000`） | 互联默认从设备 | DECERR | 同上 |

cache 收到非 OKAY 响应时放弃行填充并向 CPU 报 `err`，不会把错误数据留在行里。定向测试见 `tests/programs/mem_06_bus_fault.c`。
