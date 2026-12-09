// =============================================================================
// mem_stage —— 基于 valid/ready 数据总线（dbus）的访存级
// =============================================================================
// - 统一通过 dbus 访问内存与外设，不再内置 DCache 或地址分区。
// - 支持任意总线延迟；读响应到达同拍通过 load_rdata_forward_o 向 EX1 前递。
// - 总线返回 err=1 时转换为 Load / Store Access Fault 异常。
// =============================================================================
module mem_stage
    import bus_pkg::*;
    import cpu_csr_pkg::*;
    import cpu_ex_pkg::*;
    import cpu_mem_pkg::*;
(
    input  logic         clk,
    input  logic         rst,

    input  logic         ex_mem_valid_i,
    input  logic         request_enable_i,
    input  logic         downstream_ready_i,

    /* verilator lint_off UNUSEDSIGNAL */
    input  ex_mem_data_t data_i, // 分支恢复与预测器训练字段在 rv32_core 顶层消费
    /* verilator lint_on UNUSEDSIGNAL */
    input  ex_mem_ctrl_t ctrl_i,

    // 数据总线
    output logic         dbus_req_valid,
    input  logic         dbus_req_ready,
    output bus_req_t     dbus_req,
    input  logic         dbus_rsp_valid,
    output logic         dbus_rsp_ready,
    input  bus_rsp_t     dbus_rsp,

    output mem_wb_data_t data_o,
    output mem_wb_ctrl_t ctrl_o,
    output logic         result_valid_o,
    output logic         result_forward_valid_o,
    output logic [31:0]  load_rdata_forward_o,
    output logic         allowin_o
);

    wire [1:0] addr_offset = data_i.addr_offset;

    function automatic logic [31:0] format_load(
        input logic [31:0] raw_word,
        input logic [1:0]  offset,
        input logic [1:0]  mem_size,
        input logic        mem_unsigned
    );
        logic [7:0]  selected_byte;
        logic [15:0] selected_half;
        unique case (offset)
            2'd0: selected_byte = raw_word[7:0];
            2'd1: selected_byte = raw_word[15:8];
            2'd2: selected_byte = raw_word[23:16];
            default: selected_byte = raw_word[31:24];
        endcase
        selected_half = offset[1] ? raw_word[31:16] : raw_word[15:0];
        unique case (mem_size)
            2'b00: format_load = mem_unsigned
                               ? {24'b0, selected_byte}
                               : {{24{selected_byte[7]}}, selected_byte};
            2'b01: format_load = mem_unsigned
                               ? {16'b0, selected_half}
                               : {{16{selected_half[15]}}, selected_half};
            default: format_load = raw_word;
        endcase
    endfunction

    logic [3:0]  wstrb;
    logic [31:0] wdata;

    always_comb begin
        wstrb = 4'b0000;
        if (ctrl_i.store) begin
            unique case (ctrl_i.mem_size)
                2'b00:   wstrb = 4'b0001 << addr_offset;
                2'b01:   wstrb = 4'b0011 << {addr_offset[1], 1'b0};
                2'b10:   wstrb = 4'b1111;
                default: wstrb = 4'b0000;
            endcase
        end
    end

    always_comb begin
        unique case (ctrl_i.mem_size)
            2'b00:   wdata = {4{data_i.rs2_val[7:0]}};
            2'b01:   wdata = {2{data_i.rs2_val[15:0]}};
            default: wdata = data_i.rs2_val;
        endcase
    end

    logic req_locked_q;
    logic wait_rsp_q;

    wire need_bus  = ex_mem_valid_i && (ctrl_i.load || ctrl_i.store) && !ctrl_i.exc_valid;
    wire start_req = !req_locked_q && !wait_rsp_q && need_bus && request_enable_i;

    assign dbus_req_valid = req_locked_q || start_req;
    assign dbus_req       = '{
        addr:  {data_i.alu_result[31:2], 2'b00},
        we:    ctrl_i.store,
        wdata: wdata,
        wstrb: wstrb
    };
    assign dbus_rsp_ready = wait_rsp_q && downstream_ready_i;

    always_ff @(posedge clk) begin
        if (rst) begin
            req_locked_q <= 1'b0;
            wait_rsp_q   <= 1'b0;
        end else if (dbus_req_valid) begin
            if (dbus_req_ready) begin
                req_locked_q <= 1'b0;
                wait_rsp_q   <= 1'b1;
            end else begin
                req_locked_q <= 1'b1;
            end
        end else if (wait_rsp_q && dbus_rsp_valid && dbus_rsp_ready) begin
            wait_rsp_q <= 1'b0;
        end
    end

    wire active_bus = need_bus && (request_enable_i || req_locked_q || wait_rsp_q);
    wire mem_done   = active_bus ? (wait_rsp_q && dbus_rsp_valid) : 1'b1;
    wire bus_err    = wait_rsp_q && dbus_rsp_valid && dbus_rsp.err;

    assign result_valid_o         = ex_mem_valid_i && mem_done;
    assign result_forward_valid_o = ex_mem_valid_i && ctrl_i.load && !ctrl_i.exc_valid &&
                                    wait_rsp_q && dbus_rsp_valid && !dbus_rsp.err;
    assign load_rdata_forward_o   = dbus_rsp.rdata;
    assign allowin_o              = !ex_mem_valid_i || (result_valid_o && downstream_ready_i);

    wire [31:0] load_result = format_load(
        dbus_rsp.rdata,
        addr_offset,
        ctrl_i.mem_size,
        ctrl_i.mem_unsigned
    );

    assign data_o.pc        = data_i.pc;
    assign data_o.instr     = data_i.instr;
    assign data_o.rd        = data_i.rd;
    assign data_o.wb_value  = ctrl_i.load ? load_result : data_i.bypass_value;
    assign data_o.next_pc   = ((ctrl_i.branch || ctrl_i.jump) && data_i.actual_taken)
                            ? data_i.actual_target
                            : data_i.pc_plus4;
    assign data_o.csr_addr  = data_i.csr_addr;
    assign data_o.csr_wdata = data_i.csr_wdata;

    assign ctrl_o.rd_valid  = ctrl_i.rd_valid && !bus_err;
    assign ctrl_o.csr       = ctrl_i.csr;
    assign ctrl_o.csr_write = ctrl_i.csr_write;
    assign ctrl_o.sys_mret  = ctrl_i.sys_mret;

    always_comb begin
        ctrl_o.exc_valid = ctrl_i.exc_valid;
        ctrl_o.exc_cause = ctrl_i.exc_cause;
        ctrl_o.exc_tval  = ctrl_i.exc_tval;
        if (!ctrl_i.exc_valid && bus_err) begin
            ctrl_o.exc_valid = 1'b1;
            ctrl_o.exc_cause = ctrl_i.load ? CAUSE_LOAD_ACCESS : CAUSE_STORE_ACCESS;
            ctrl_o.exc_tval  = data_i.alu_result;
        end
    end

endmodule
