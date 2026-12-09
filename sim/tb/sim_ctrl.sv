// =============================================================================
// sim_ctrl —— 仿真控制设备
// =============================================================================
//   +0x0  EXIT   写：结束仿真，写入的值就是退出码（0 = PASS，其它 = FAIL）
// =============================================================================
module sim_ctrl
    import bus_pkg::*;
(
    input  logic     clk,
    input  logic     rst,

    input  logic     req_valid,
    output logic     req_ready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  bus_req_t req,         // 只用到地址低位、we 和 wdata
    /* verilator lint_on UNUSEDSIGNAL */
    output logic     rsp_valid,
    input  logic     rsp_ready,
    output bus_rsp_t rsp
);

    import "DPI-C" function void dpi_sim_exit(input int unsigned code);

    localparam logic [11:0] EXIT = 12'h000;

    logic rsp_valid_q;

    assign req_ready = !rsp_valid_q;
    assign rsp_valid = rsp_valid_q;
    assign rsp       = '0;

    always_ff @(posedge clk) begin
        if (rst) begin
            rsp_valid_q <= 1'b0;
        end else begin
            if (rsp_valid_q && rsp_ready)
                rsp_valid_q <= 1'b0;

            if (req_valid && req_ready) begin
                rsp_valid_q <= 1'b1;
                if (req.we && req.addr[11:0] == EXIT)
                    dpi_sim_exit(req.wdata);
            end
        end
    end

endmodule
