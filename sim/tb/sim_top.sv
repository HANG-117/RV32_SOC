// =============================================================================
// sim_top —— 仿真顶层：rv32_core + Cache + AXI4-Lite 互联 + 内存 / 外设
// =============================================================================
//
//   rv32_core.ibus ──> icache ──┐
//                               ├──> axi_lite_xbar ──┬──> axi_lite_ram（RAM）
//   rv32_core.dbus ──> dcache ──┘                    └──> axi2bus ──> bus_decoder
//                                                                       ├── clint
//                                                                       ├── uart
//                                                                       └── sim_ctrl
//
// - 核心只认 bus_pkg 的 req/rsp 协议，Cache 把它翻译成 AXI4-Lite。
// - 互联按地址把 RAM 和外设窗口分开；外设窗口整体交给 axi2bus，
//   再由 bus_decoder 分到各个外设，窗口内未命中的地址回 err。
// - 运行时加 +no_cache 让两个 Cache 全部走单拍旁路，用来对比性能 / 排查问题。
// =============================================================================
module sim_top
    import bus_pkg::*;
    import axi_pkg::*;
    import soc_pkg::*;
(
    input  logic        clk,
    input  logic        rst,

    // 提交信息，C++ 侧用来做差分测试和 trace
    output logic        commit_valid,
    output logic [31:0] commit_pc,
    output logic [31:0] commit_inst,
    output logic        commit_rd_we,
    output logic [4:0]  commit_rd,
    output logic [31:0] commit_rd_wdata,
    output logic        commit_trap
);

    logic cache_bypass;
    initial cache_bypass = $test$plusargs("no_cache");

    // ------------------------------------------------------------------ 核心
    logic     ibus_req_valid, ibus_req_ready, ibus_rsp_valid, ibus_rsp_ready;
    bus_req_t ibus_req;
    bus_rsp_t ibus_rsp;

    logic     dbus_req_valid, dbus_req_ready, dbus_rsp_valid, dbus_rsp_ready;
    bus_req_t dbus_req;
    bus_rsp_t dbus_rsp;

    logic        irq_timer, irq_soft;
    logic [63:0] mtime;

    rv32_core #(.RESET_PC(RESET_PC)) u_core (
        .clk               (clk),
        .rst               (rst),
        .ibus_req_valid    (ibus_req_valid),
        .ibus_req_ready    (ibus_req_ready),
        .ibus_req          (ibus_req),
        .ibus_rsp_valid    (ibus_rsp_valid),
        .ibus_rsp_ready    (ibus_rsp_ready),
        .ibus_rsp          (ibus_rsp),
        .dbus_req_valid    (dbus_req_valid),
        .dbus_req_ready    (dbus_req_ready),
        .dbus_req          (dbus_req),
        .dbus_rsp_valid    (dbus_rsp_valid),
        .dbus_rsp_ready    (dbus_rsp_ready),
        .dbus_rsp          (dbus_rsp),
        .irq_timer_i       (irq_timer),
        .irq_soft_i        (irq_soft),
        .irq_ext_i         (1'b0),
        .mtime_i           (mtime),
        .commit_valid_o    (commit_valid),
        .commit_pc_o       (commit_pc),
        .commit_inst_o     (commit_inst),
        .commit_rd_we_o    (commit_rd_we),
        .commit_rd_o       (commit_rd),
        .commit_rd_wdata_o (commit_rd_wdata),
        .commit_trap_o     (commit_trap)
    );

    // ------------------------------------------------------------------ Cache
    localparam int NM = 2;      // 0 = 取指，1 = 数据
    localparam int NS = 2;      // 0 = RAM，1 = 外设窗口

    // ICache 只读，主端口 0 的写通道信号恒空闲
    /* verilator lint_off UNUSEDSIGNAL */
    logic    [NM-1:0] m_awvalid, m_awready, m_wvalid, m_wready;
    logic    [NM-1:0] m_bvalid, m_bready, m_arvalid, m_arready, m_rvalid, m_rready;
    axi_aw_t [NM-1:0] m_aw;
    axi_w_t  [NM-1:0] m_w;
    axi_b_t  [NM-1:0] m_b;
    /* verilator lint_on UNUSEDSIGNAL */
    axi_ar_t [NM-1:0] m_ar;
    axi_r_t  [NM-1:0] m_r;

    logic        snoop_valid;
    logic [31:0] snoop_addr;

    icache #(
        .CACHE_BASE (RAM_BASE),
        .CACHE_SIZE (RAM_SIZE)
    ) u_icache (
        .clk           (clk),
        .rst           (rst),
        .bypass_i      (cache_bypass),
        .req_valid     (ibus_req_valid),
        .req_ready     (ibus_req_ready),
        .req           (ibus_req),
        .rsp_valid     (ibus_rsp_valid),
        .rsp_ready     (ibus_rsp_ready),
        .rsp           (ibus_rsp),
        .snoop_valid_i (snoop_valid),
        .snoop_addr_i  (snoop_addr),
        .m_arvalid     (m_arvalid[0]),
        .m_arready     (m_arready[0]),
        .m_ar          (m_ar[0]),
        .m_rvalid      (m_rvalid[0]),
        .m_rready      (m_rready[0]),
        .m_r           (m_r[0])
    );

    // ICache 只读，写通道恒空闲
    assign m_awvalid[0] = 1'b0;
    assign m_aw[0]      = '0;
    assign m_wvalid[0]  = 1'b0;
    assign m_w[0]       = '0;
    assign m_bready[0]  = 1'b0;

    dcache #(
        .CACHE_BASE (RAM_BASE),
        .CACHE_SIZE (RAM_SIZE)
    ) u_dcache (
        .clk           (clk),
        .rst           (rst),
        .bypass_i      (cache_bypass),
        .req_valid     (dbus_req_valid),
        .req_ready     (dbus_req_ready),
        .req           (dbus_req),
        .rsp_valid     (dbus_rsp_valid),
        .rsp_ready     (dbus_rsp_ready),
        .rsp           (dbus_rsp),
        .snoop_valid_o (snoop_valid),
        .snoop_addr_o  (snoop_addr),
        .m_awvalid     (m_awvalid[1]),
        .m_awready     (m_awready[1]),
        .m_aw          (m_aw[1]),
        .m_wvalid      (m_wvalid[1]),
        .m_wready      (m_wready[1]),
        .m_w           (m_w[1]),
        .m_bvalid      (m_bvalid[1]),
        .m_bready      (m_bready[1]),
        .m_b           (m_b[1]),
        .m_arvalid     (m_arvalid[1]),
        .m_arready     (m_arready[1]),
        .m_ar          (m_ar[1]),
        .m_rvalid      (m_rvalid[1]),
        .m_rready      (m_rready[1]),
        .m_r           (m_r[1])
    );

    // ------------------------------------------------------------------ AXI 互联
    logic    [NS-1:0] s_awvalid, s_awready, s_wvalid, s_wready;
    logic    [NS-1:0] s_bvalid, s_bready, s_arvalid, s_arready, s_rvalid, s_rready;
    axi_aw_t [NS-1:0] s_aw;
    axi_w_t  [NS-1:0] s_w;
    axi_b_t  [NS-1:0] s_b;
    axi_ar_t [NS-1:0] s_ar;
    axi_r_t  [NS-1:0] s_r;

    // 打包数组高位在前：{1, 0}
    axi_lite_xbar #(
        .NM   (NM),
        .NS   (NS),
        .BASE ({IO_BASE, RAM_BASE}),
        .SIZE ({IO_SIZE, RAM_SIZE})
    ) u_xbar (
        .clk       (clk),
        .rst       (rst),
        .m_awvalid (m_awvalid),
        .m_awready (m_awready),
        .m_aw      (m_aw),
        .m_wvalid  (m_wvalid),
        .m_wready  (m_wready),
        .m_w       (m_w),
        .m_bvalid  (m_bvalid),
        .m_bready  (m_bready),
        .m_b       (m_b),
        .m_arvalid (m_arvalid),
        .m_arready (m_arready),
        .m_ar      (m_ar),
        .m_rvalid  (m_rvalid),
        .m_rready  (m_rready),
        .m_r       (m_r),
        .s_awvalid (s_awvalid),
        .s_awready (s_awready),
        .s_aw      (s_aw),
        .s_wvalid  (s_wvalid),
        .s_wready  (s_wready),
        .s_w       (s_w),
        .s_bvalid  (s_bvalid),
        .s_bready  (s_bready),
        .s_b       (s_b),
        .s_arvalid (s_arvalid),
        .s_arready (s_arready),
        .s_ar      (s_ar),
        .s_rvalid  (s_rvalid),
        .s_rready  (s_rready),
        .s_r       (s_r)
    );

    // ------------------------------------------------------------------ RAM
    axi_lite_ram u_ram (
        .clk       (clk),
        .rst       (rst),
        .s_awvalid (s_awvalid[0]),
        .s_awready (s_awready[0]),
        .s_aw      (s_aw[0]),
        .s_wvalid  (s_wvalid[0]),
        .s_wready  (s_wready[0]),
        .s_w       (s_w[0]),
        .s_bvalid  (s_bvalid[0]),
        .s_bready  (s_bready[0]),
        .s_b       (s_b[0]),
        .s_arvalid (s_arvalid[0]),
        .s_arready (s_arready[0]),
        .s_ar      (s_ar[0]),
        .s_rvalid  (s_rvalid[0]),
        .s_rready  (s_rready[0]),
        .s_r       (s_r[0])
    );

    // ------------------------------------------------------------------ 外设窗口
    logic     io_req_valid, io_req_ready, io_rsp_valid, io_rsp_ready;
    bus_req_t io_req;
    bus_rsp_t io_rsp;

    axi2bus u_io_bridge (
        .clk         (clk),
        .rst         (rst),
        .s_awvalid   (s_awvalid[1]),
        .s_awready   (s_awready[1]),
        .s_aw        (s_aw[1]),
        .s_wvalid    (s_wvalid[1]),
        .s_wready    (s_wready[1]),
        .s_w         (s_w[1]),
        .s_bvalid    (s_bvalid[1]),
        .s_bready    (s_bready[1]),
        .s_b         (s_b[1]),
        .s_arvalid   (s_arvalid[1]),
        .s_arready   (s_arready[1]),
        .s_ar        (s_ar[1]),
        .s_rvalid    (s_rvalid[1]),
        .s_rready    (s_rready[1]),
        .s_r         (s_r[1]),
        .m_req_valid (io_req_valid),
        .m_req_ready (io_req_ready),
        .m_req       (io_req),
        .m_rsp_valid (io_rsp_valid),
        .m_rsp_ready (io_rsp_ready),
        .m_rsp       (io_rsp)
    );

    localparam int P_CLINT = 0;
    localparam int P_UART  = 1;
    localparam int P_CTRL  = 2;
    localparam int PN      = 3;

    logic     [PN-1:0] p_req_valid, p_req_ready, p_rsp_valid, p_rsp_ready;
    bus_req_t          p_req;
    bus_rsp_t [PN-1:0] p_rsp;

    // 打包数组高位在前：{2, 1, 0}
    bus_decoder #(
        .N    (PN),
        .BASE ({SIMCTRL_BASE, UART_BASE, CLINT_BASE}),
        .SIZE ({SIMCTRL_SIZE, UART_SIZE, CLINT_SIZE})
    ) u_periph_dec (
        .clk         (clk),
        .rst         (rst),
        .m_req_valid (io_req_valid),
        .m_req_ready (io_req_ready),
        .m_req       (io_req),
        .m_rsp_valid (io_rsp_valid),
        .m_rsp_ready (io_rsp_ready),
        .m_rsp       (io_rsp),
        .s_req_valid (p_req_valid),
        .s_req_ready (p_req_ready),
        .s_req       (p_req),
        .s_rsp_valid (p_rsp_valid),
        .s_rsp_ready (p_rsp_ready),
        .s_rsp       (p_rsp)
    );

    clint u_clint (
        .clk(clk), .rst(rst),
        .req_valid(p_req_valid[P_CLINT]), .req_ready(p_req_ready[P_CLINT]), .req(p_req),
        .rsp_valid(p_rsp_valid[P_CLINT]), .rsp_ready(p_rsp_ready[P_CLINT]), .rsp(p_rsp[P_CLINT]),
        .irq_timer_o(irq_timer), .irq_soft_o(irq_soft), .mtime_o(mtime)
    );

    sim_uart u_uart (
        .clk(clk), .rst(rst),
        .req_valid(p_req_valid[P_UART]), .req_ready(p_req_ready[P_UART]), .req(p_req),
        .rsp_valid(p_rsp_valid[P_UART]), .rsp_ready(p_rsp_ready[P_UART]), .rsp(p_rsp[P_UART])
    );

    sim_ctrl u_ctrl (
        .clk(clk), .rst(rst),
        .req_valid(p_req_valid[P_CTRL]), .req_ready(p_req_ready[P_CTRL]), .req(p_req),
        .rsp_valid(p_rsp_valid[P_CTRL]), .rsp_ready(p_rsp_ready[P_CTRL]), .rsp(p_rsp[P_CTRL])
    );

endmodule
