// =============================================================================
// sim_uart —— 仿真 UART（寄存器接口和原 mycpu 的 UART 保持一致）
// =============================================================================
//   +0x0  TXDATA  写：发送一个字节（输出到 stdout）
//   +0x4  RXDATA  读：取出一个接收字节（来自 stdin），读后出队
//   +0x8  STATUS  bit0 = RX_VALID（有数据可读），bit1 = TX_BUSY（仿真中恒为 0）
//
// 收发缓冲在 C++ 侧（sim/csrc/uart.cpp）。
// TODO：以后需要真实时序时，在 rtl/periph 下实现可综合 UART，替换本模型。
// =============================================================================
module sim_uart
    import bus_pkg::*;
(
    input  logic     clk,
    input  logic     rst,

    input  logic     req_valid,
    output logic     req_ready,
    input  bus_req_t req,
    output logic     rsp_valid,
    input  logic     rsp_ready,
    output bus_rsp_t rsp
);

    import "DPI-C" function void dpi_uart_putc   (input byte unsigned ch);
    import "DPI-C" function bit  dpi_uart_rx_valid();
    import "DPI-C" function int  dpi_uart_rx_pop ();

    localparam logic [11:0] TXDATA = 12'h000;
    localparam logic [11:0] RXDATA = 12'h004;
    localparam logic [11:0] STATUS = 12'h008;

    logic        rsp_valid_q;
    logic [31:0] rdata_q;

    wire req_fire = req_valid && req_ready;

    assign req_ready = !rsp_valid_q;
    assign rsp_valid = rsp_valid_q;
    assign rsp.rdata = rdata_q;
    assign rsp.err   = 1'b0;

    always_ff @(posedge clk) begin
        if (rst) begin
            rsp_valid_q <= 1'b0;
            rdata_q     <= '0;
        end else begin
            if (rsp_valid_q && rsp_ready)
                rsp_valid_q <= 1'b0;

            if (req_fire) begin
                rsp_valid_q <= 1'b1;
                rdata_q     <= '0;
                if (req.we) begin
                    if (req.addr[11:0] == TXDATA && req.wstrb[0])
                        dpi_uart_putc(req.wdata[7:0]);
                end else begin
                    unique case (req.addr[11:0])
                        RXDATA:  rdata_q <= dpi_uart_rx_valid() ? {24'd0, 8'(dpi_uart_rx_pop())} : '0;
                        STATUS:  rdata_q <= {30'd0, 1'b0, dpi_uart_rx_valid()};
                        default: rdata_q <= '0;
                    endcase
                end
            end
        end
    end

endmodule
