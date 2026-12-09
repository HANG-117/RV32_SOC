# 总线协议

定义在 [bus_pkg.sv](../rtl/pkg/bus_pkg.sv)。取指总线（ibus）和数据总线（dbus）使用同一套协议。

## 信号

| 通道 | 信号 | 方向 | 说明 |
|---|---|---|---|
| 请求 | `req_valid` | M→S | 请求有效 |
| | `req_ready` | S→M | slave 可以接收 |
| | `req.addr` | M→S | 字节地址 |
| | `req.we` | M→S | 1 = 写 |
| | `req.wdata` | M→S | 写数据，已按字节通道对齐 |
| | `req.wstrb` | M→S | 字节写使能 |
| 响应 | `rsp_valid` | S→M | 响应有效 |
| | `rsp_ready` | M→S | master 可以接收 |
| | `rsp.rdata` | S→M | 读数据（整字） |
| | `rsp.err` | S→M | 访问错误 |

## 规则

1. 在 `valid && ready` 的时钟沿完成握手。
2. `valid` 拉高后，握手之前不能撤销，payload 也不能变。
3. `valid` 不能依赖 `ready`，`ready` 可以依赖 `valid`。
4. 响应按请求顺序返回。
5. 最早在请求握手的下一个周期给出响应，请求和响应之间没有组合通路。
6. 写请求也有响应（相当于 AXI 的 B 通道），用来确认写入完成和报告错误。

```mermaid
sequenceDiagram
    participant M as master (core)
    participant S as slave
    M->>S: req_valid=1, addr, we, wdata, wstrb
    S-->>M: req_ready=1（握手）
    Note over S: 等待 N 个周期
    S->>M: rsp_valid=1, rdata, err
    M-->>S: rsp_ready=1（握手）
```

## 对应到 AXI4

| 本协议 | AXI4 |
|---|---|
| req（we=0） | AR 通道 |
| req（we=1） | AW + W 通道 |
| rsp（读） | R 通道 |
| rsp（写） | B 通道 |
| `err` | `RRESP/BRESP = SLVERR/DECERR` |

以后新增 `rtl/bus/bus2axi.sv`，在 `rv32_core` 和互联之间做转换。核心只依赖本协议，所以不用修改。
加 cache 时，cache 也放在这两条总线和 AXI 之间。

## 当前互联

- `bus_decoder`：1 个 master 接 N 个 slave，同一时刻只允许一笔未完成的传输。以后核心需要多笔 outstanding 时再升级。
- 仿真内存 `sim_mem_port` 的延迟由 `+mem_latency=N`（固定）或 `+mem_latency_rand=N`（随机，范围 [0, N]）控制，用来覆盖核心的 stall 路径。
