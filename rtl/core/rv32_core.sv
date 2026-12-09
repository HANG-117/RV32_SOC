// =============================================================================
// rv32_core —— RV32IM_Zicsr 六级流水线核心（顶层端口定义）
// =============================================================================
// TODO(迁移第 1~3 步)：把 ../mycpu 的流水线迁移进来，端口保持不变。
// 当前是占位实现：不发起任何访问，用来先打通仿真框架。
// =============================================================================
/* verilator lint_off UNUSEDSIGNAL */
module rv32_core
    import bus_pkg::*;
#(
    parameter logic [31:0] RESET_PC = 32'h8000_0000
) (
    input  logic        clk,
    input  logic        rst,            // 高电平同步复位

    // 取指总线
    output logic        ibus_req_valid,
    input  logic        ibus_req_ready,
    output bus_req_t    ibus_req,
    input  logic        ibus_rsp_valid,
    output logic        ibus_rsp_ready,
    input  bus_rsp_t    ibus_rsp,

    // 数据总线
    output logic        dbus_req_valid,
    input  logic        dbus_req_ready,
    output bus_req_t    dbus_req,
    input  logic        dbus_rsp_valid,
    output logic        dbus_rsp_ready,
    input  bus_rsp_t    dbus_rsp,

    // 中断与时间
    input  logic        irq_timer_i,
    input  logic        irq_soft_i,
    input  logic        irq_ext_i,
    input  logic [63:0] mtime_i,

    // 提交信息（供差分测试和 trace 使用，每条退休指令一个周期有效）
    output logic        commit_valid_o,
    output logic [31:0] commit_pc_o,
    output logic [31:0] commit_inst_o,
    output logic        commit_rd_we_o,
    output logic [4:0]  commit_rd_o,
    output logic [31:0] commit_rd_wdata_o,
    output logic        commit_trap_o     // 本条指令触发异常或进入中断
);

    assign ibus_req_valid    = 1'b0;
    assign ibus_req          = '{addr: RESET_PC, we: 1'b0, wdata: '0, wstrb: '0};
    assign ibus_rsp_ready    = 1'b1;

    assign dbus_req_valid    = 1'b0;
    assign dbus_req          = '0;
    assign dbus_rsp_ready    = 1'b1;

    assign commit_valid_o    = 1'b0;
    assign commit_pc_o       = '0;
    assign commit_inst_o     = '0;
    assign commit_rd_we_o    = 1'b0;
    assign commit_rd_o       = '0;
    assign commit_rd_wdata_o = '0;
    assign commit_trap_o     = 1'b0;

endmodule
/* verilator lint_on UNUSEDSIGNAL */
