// =============================================================================
// soc_pkg —— 仿真 SoC 地址映射
// =============================================================================
// 修改这里时，要同步修改 sw/common/platform.h 和 docs/memory_map.md。
// =============================================================================
package soc_pkg;

    // 复位后从这里开始取指
    localparam logic [31:0] RESET_PC     = 32'h8000_0000;

    // 统一内存：代码和数据放在一起
    localparam logic [31:0] RAM_BASE     = 32'h8000_0000;
    localparam logic [31:0] RAM_SIZE     = 32'h1000_0000;   // 256 MB

    // CLINT（SiFive 标准布局）
    localparam logic [31:0] CLINT_BASE   = 32'h0200_0000;
    localparam logic [31:0] CLINT_SIZE   = 32'h0001_0000;

    // UART（仿真模型，TX 输出到 stdout，RX 读取 stdin）
    localparam logic [31:0] UART_BASE    = 32'h1000_0000;
    localparam logic [31:0] UART_SIZE    = 32'h0000_1000;

    // 仿真控制（写退出码结束仿真）
    localparam logic [31:0] SIMCTRL_BASE = 32'h1000_1000;
    localparam logic [31:0] SIMCTRL_SIZE = 32'h0000_1000;

    // 外设窗口：AXI 互联把这一段整体交给 axi2bus + bus_decoder，
    // 窗口内没有命中任何外设的地址由 bus_decoder 回 err。
    localparam logic [31:0] IO_BASE      = 32'h0000_0000;
    localparam logic [31:0] IO_SIZE      = 32'h2000_0000;   // 512 MB，覆盖上面三个外设

endpackage
