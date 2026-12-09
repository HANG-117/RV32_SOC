// =============================================================================
// sim_top —— 仿真顶层：rv32_core + 总线 + 内存 + 外设
// =============================================================================
//
//   rv32_core.ibus ──> ibus_dec ──> mem_i (RAM)
//   rv32_core.dbus ──> dbus_dec ──> mem_d (RAM) / clint / uart / sim_ctrl
//
// mem_i 和 mem_d 是同一块 C++ 内存的两个端口。
// 以后接 AXI：在 rv32_core 和译码器之间插入 bus2axi，后端换成 AXI 互联。
// =============================================================================
module sim_top
    import bus_pkg::*;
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

    // ------------------------------------------------------------------ 取指通路
    logic     [0:0] imem_req_valid, imem_req_ready, imem_rsp_valid, imem_rsp_ready;
    bus_req_t       imem_req;
    bus_rsp_t [0:0] imem_rsp;

    bus_decoder #(
        .N    (1),
        .BASE ({RAM_BASE}),
        .SIZE ({RAM_SIZE})
    ) u_ibus_dec (
        .clk         (clk),
        .rst         (rst),
        .m_req_valid (ibus_req_valid),
        .m_req_ready (ibus_req_ready),
        .m_req       (ibus_req),
        .m_rsp_valid (ibus_rsp_valid),
        .m_rsp_ready (ibus_rsp_ready),
        .m_rsp       (ibus_rsp),
        .s_req_valid (imem_req_valid),
        .s_req_ready (imem_req_ready),
        .s_req       (imem_req),
        .s_rsp_valid (imem_rsp_valid),
        .s_rsp_ready (imem_rsp_ready),
        .s_rsp       (imem_rsp)
    );

    sim_mem_port u_mem_i (
        .clk       (clk),
        .rst       (rst),
        .req_valid (imem_req_valid[0]),
        .req_ready (imem_req_ready[0]),
        .req       (imem_req),
        .rsp_valid (imem_rsp_valid[0]),
        .rsp_ready (imem_rsp_ready[0]),
        .rsp       (imem_rsp[0])
    );

    // ------------------------------------------------------------------ 数据通路
    localparam int D_RAM   = 0;
    localparam int D_CLINT = 1;
    localparam int D_UART  = 2;
    localparam int D_CTRL  = 3;
    localparam int DN      = 4;

    logic     [DN-1:0] d_req_valid, d_req_ready, d_rsp_valid, d_rsp_ready;
    bus_req_t          d_req;
    bus_rsp_t [DN-1:0] d_rsp;

    // 打包数组高位在前：{3, 2, 1, 0}
    bus_decoder #(
        .N    (DN),
        .BASE ({SIMCTRL_BASE, UART_BASE, CLINT_BASE, RAM_BASE}),
        .SIZE ({SIMCTRL_SIZE, UART_SIZE, CLINT_SIZE, RAM_SIZE})
    ) u_dbus_dec (
        .clk         (clk),
        .rst         (rst),
        .m_req_valid (dbus_req_valid),
        .m_req_ready (dbus_req_ready),
        .m_req       (dbus_req),
        .m_rsp_valid (dbus_rsp_valid),
        .m_rsp_ready (dbus_rsp_ready),
        .m_rsp       (dbus_rsp),
        .s_req_valid (d_req_valid),
        .s_req_ready (d_req_ready),
        .s_req       (d_req),
        .s_rsp_valid (d_rsp_valid),
        .s_rsp_ready (d_rsp_ready),
        .s_rsp       (d_rsp)
    );

    sim_mem_port u_mem_d (
        .clk(clk), .rst(rst),
        .req_valid(d_req_valid[D_RAM]), .req_ready(d_req_ready[D_RAM]), .req(d_req),
        .rsp_valid(d_rsp_valid[D_RAM]), .rsp_ready(d_rsp_ready[D_RAM]), .rsp(d_rsp[D_RAM])
    );

    clint u_clint (
        .clk(clk), .rst(rst),
        .req_valid(d_req_valid[D_CLINT]), .req_ready(d_req_ready[D_CLINT]), .req(d_req),
        .rsp_valid(d_rsp_valid[D_CLINT]), .rsp_ready(d_rsp_ready[D_CLINT]), .rsp(d_rsp[D_CLINT]),
        .irq_timer_o(irq_timer), .irq_soft_o(irq_soft), .mtime_o(mtime)
    );

    sim_uart u_uart (
        .clk(clk), .rst(rst),
        .req_valid(d_req_valid[D_UART]), .req_ready(d_req_ready[D_UART]), .req(d_req),
        .rsp_valid(d_rsp_valid[D_UART]), .rsp_ready(d_rsp_ready[D_UART]), .rsp(d_rsp[D_UART])
    );

    sim_ctrl u_ctrl (
        .clk(clk), .rst(rst),
        .req_valid(d_req_valid[D_CTRL]), .req_ready(d_req_ready[D_CTRL]), .req(d_req),
        .rsp_valid(d_rsp_valid[D_CTRL]), .rsp_ready(d_rsp_ready[D_CTRL]), .rsp(d_rsp[D_CTRL])
    );

endmodule
