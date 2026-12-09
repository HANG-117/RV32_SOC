// =============================================================================
// bus_pkg —— 核心与 SoC 之间的简化总线协议
// =============================================================================
// 取指总线（ibus）和数据总线（dbus）使用同一套协议：
//
//   请求通道  master -> slave : req_valid, req (bus_req_t)
//             slave  -> master: req_ready
//   响应通道  slave  -> master: rsp_valid, rsp (bus_rsp_t)
//             master -> slave : rsp_ready
//
// 规则（和 AXI 的 valid/ready 规则一致）：
//   1. valid 拉高后，在握手（valid && ready）之前不能撤销，payload 不能变化。
//   2. valid 不能依赖 ready；ready 可以依赖 valid。
//   3. 响应按请求顺序返回。
//   4. slave 最早在请求握手的下一个周期给出响应（请求和响应之间没有组合通路）。
//
// 以后接 AXI4 时：req(we=0) 对应 AR，req(we=1) 对应 AW+W，
// rsp 对应 R 或 B；只需要新增 bus2axi 桥，核心不用修改。
// =============================================================================
package bus_pkg;

    typedef struct packed {
        logic [31:0] addr;   // 字节地址；数据访问按 wstrb 对齐到 4 字节
        logic        we;     // 1 = 写，0 = 读
        logic [31:0] wdata;  // 写数据（已按字节通道对齐）
        logic [3:0]  wstrb;  // 写字节使能；读请求时忽略
    } bus_req_t;

    typedef struct packed {
        logic [31:0] rdata;  // 读数据（4 字节对齐的整字）
        logic        err;    // 1 = 访问错误（地址未映射等），对应 AXI 的 SLVERR/DECERR
    } bus_rsp_t;

endpackage
