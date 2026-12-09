// =============================================================================
// axi_pkg —— AXI4-Lite 总线定义
// =============================================================================
// 只实现 AXI4-Lite：每笔传输固定 1 拍、数据宽度等于总线宽度，因此没有
// AxLEN / AxSIZE / AxBURST / AxID / WLAST / RLAST，也不支持窄传输和独占访问。
//
//   写地址 AW : awvalid / awready / awaddr / awprot
//   写数据 W  : wvalid  / wready  / wdata  / wstrb
//   写响应 B  : bvalid  / bready  / bresp
//   读地址 AR : arvalid / arready / araddr / arprot
//   读数据 R  : rvalid  / rready  / rdata  / rresp
//
// 握手规则和 bus_pkg 一致：
//   1. valid 拉高后，握手前不能撤销，payload 不能变。
//   2. valid 不能依赖 ready；ready 可以依赖 valid。
//   3. 同一通道内响应按请求顺序返回；读通道和写通道相互独立。
//   4. B 响应必须在 AW 和 W 都握手之后才能给出。
//
// 和 bus_pkg 的对应关系见 rtl/bus/axi2bus.sv 与 docs/bus_protocol.md。
// =============================================================================
package axi_pkg;

    localparam int AXI_ADDR_W = 32;
    localparam int AXI_DATA_W = 32;
    localparam int AXI_STRB_W = AXI_DATA_W / 8;

    // AxPROT：[0] 特权 / [1] 非安全 / [2] 取指。本项目全部按 3'b000 发出，
    // 从设备忽略该字段，保留它是为了接口与标准 AXI4-Lite 一致。
    localparam logic [2:0] AXI_PROT_DEFAULT = 3'b000;

    localparam logic [1:0] RESP_OKAY   = 2'b00;
    /* verilator lint_off UNUSEDPARAM */
    localparam logic [1:0] RESP_EXOKAY = 2'b01;   // 本项目不使用独占访问
    /* verilator lint_on UNUSEDPARAM */
    localparam logic [1:0] RESP_SLVERR = 2'b10;   // 从设备内部错误
    localparam logic [1:0] RESP_DECERR = 2'b11;   // 地址未映射

    typedef struct packed {
        logic [AXI_ADDR_W-1:0] addr;
        logic [2:0]            prot;
    } axi_aw_t;

    typedef struct packed {
        logic [AXI_DATA_W-1:0] data;
        logic [AXI_STRB_W-1:0] strb;
    } axi_w_t;

    typedef struct packed {
        logic [1:0] resp;
    } axi_b_t;

    typedef struct packed {
        logic [AXI_ADDR_W-1:0] addr;
        logic [2:0]            prot;
    } axi_ar_t;

    typedef struct packed {
        logic [AXI_DATA_W-1:0] data;
        logic [1:0]            resp;
    } axi_r_t;

endpackage
