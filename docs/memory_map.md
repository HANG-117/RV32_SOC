# 内存映射

源头定义在 [soc_pkg.sv](../rtl/pkg/soc_pkg.sv)，软件侧对应 [platform.h](../sw/common/platform.h)，C++ 侧对应 `sim/csrc/sim.h`。改地址时三处都要改。

| 区域 | 起始地址 | 大小 | 取指 | 数据访问 |
|---|---|---|---|---|
| IO 窗口 | `0x0000_0000` | 512 MB | 否 | 是 |
| CLINT | `0x0200_0000` | 64 KB | 否 | 是 |
| UART | `0x1000_0000` | 4 KB | 否 | 是 |
| SIMCTRL | `0x1000_1000` | 4 KB | 否 | 是 |
| RAM | `0x8000_0000` | 256 MB | 是 | 是 |

- 复位 PC：`0x8000_0000`
- **IO 窗口不是外设**，只是 AXI 互联的一条译码表项：`0x0000_0000` / 512 MB 整段路由到 `axi2bus`，再由后面的 `bus_decoder` 分给 CLINT / UART / SIMCTRL。窗口内没有外设的地址由 `bus_decoder` 报 `err`（SLVERR）。
- 落在 IO 窗口和 RAM 之外的地址由互联的默认从设备回 DECERR。
- 两种错误都会让总线返回 `err=1`：取指产生 instruction access fault，访存产生 load/store access fault，`mtval` 是出错地址。
- 只有 RAM 区间会被 ICache / DCache 缓存，IO 窗口一律旁路，见 [Cache](cache.md)。

## CLINT

| 偏移 | 寄存器 | 说明 |
|---|---|---|
| `0x0000` | msip | bit0 = 机器软件中断 |
| `0x4000` / `0x4004` | mtimecmp 低 / 高 | 复位值全 1 |
| `0xBFF8` / `0xBFFC` | mtime 低 / 高 | 每个时钟周期加 1（`TICK_DIV` 可调） |

`mtime >= mtimecmp` 时拉高 `irq_timer`。核心的 `time/timeh` CSR 直接读 `mtime`。

## UART

| 偏移 | 寄存器 | 说明 |
|---|---|---|
| `0x0` | TXDATA | 写低 8 位发送，输出到 stdout |
| `0x4` | RXDATA | 读出一个字节并出队 |
| `0x8` | STATUS | bit0 = RX_VALID，bit1 = TX_BUSY（仿真中恒为 0） |

运行时加 `+interactive` 后，终端输入会进入 RX 队列（RT-Thread MSH 需要）。

## SIMCTRL

| 偏移 | 寄存器 | 说明 |
|---|---|---|
| `0x0` | EXIT | 写入后结束仿真，写入值就是退出码，0 = PASS |
