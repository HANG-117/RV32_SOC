// =============================================================================
// if_stage —— 基于 valid/ready 取指总线（ibus）的取指级
// =============================================================================
// - 遵守 AXI 风格握手规则：ibus_req_valid 拉高后保持地址和有效位稳定直到 req_ready。
// - 支持任意响应延迟（0 / 固定 / 随机）。
// - flush 发生时：尚未被 slave 接收的请求继续完成握手并标记丢弃；已在途的请求
//   等响应返回后自动丢弃，不会推入 IF/ID FIFO。
// - L1 分支预测在 issue 下一拍到达，原地修正预测元数据并在方向不一致时重定向 PC。
// =============================================================================
module if_stage
    import bus_pkg::*;
    import cpu_if_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        flush_i,
    input  logic        fetch_ready_i,

    input  logic [31:0] req_pc_i,
    input  logic        req_pred_taken_i,
    input  logic [31:0] req_pred_target_i,
    input  logic [1:0]  req_local_pht_state_i,
    input  logic [1:0]  req_global_pht_state_i,
    input  logic [1:0]  req_chooser_state_i,
    input  logic [7:0]  req_local_pht_idx_i,
    input  logic [7:0]  req_global_pht_idx_i,
    input  logic [7:0]  req_chooser_idx_i,

    input  logic        l1_valid_i,
    input  logic [31:0] l1_pc_i,
    input  logic        l1_pred_taken_i,
    input  logic [31:0] l1_pred_target_i,
    input  logic [1:0]  l1_local_pht_state_i,
    input  logic [1:0]  l1_global_pht_state_i,
    input  logic [1:0]  l1_chooser_state_i,
    input  logic [7:0]  l1_local_pht_idx_i,
    input  logic [7:0]  l1_global_pht_idx_i,
    input  logic [7:0]  l1_chooser_idx_i,

    // 取指总线
    output logic        ibus_req_valid,
    input  logic        ibus_req_ready,
    output bus_req_t    ibus_req,
    input  logic        ibus_rsp_valid,
    output logic        ibus_rsp_ready,
    input  bus_rsp_t    ibus_rsp,

    // 前端控制与输出
    output logic        issue_o,
    output logic        rsp_valid_o,
    output logic        rsp_pending_o,
    output logic        rsp_pred_taken_o,
    output if_id_data_t rsp_data_o,

    output logic        l1_correction_valid_o,
    output logic [31:0] l1_correction_target_o
);

    logic        req_locked_q;
    logic        in_flight_q;
    logic        killed_q;

    if_id_data_t pending_meta_q;
    logic        pending_pred_taken_q;
    logic [31:0] pending_fallthrough_q;

    if_id_data_t merged_meta;
    logic        merged_pred_taken;

    wire has_pending      = req_locked_q || in_flight_q;
    assign issue_o        = !rst && !has_pending && fetch_ready_i && !flush_i;
    assign rsp_pending_o  = has_pending;

    // 请求通道：一旦发起（issue_o），若当拍未 ready 则锁存保持，直到握手完成
    assign ibus_req_valid = req_locked_q || issue_o;
    assign ibus_req       = '{
        addr:  req_locked_q ? pending_meta_q.pc : req_pc_i,
        we:    1'b0,
        wdata: 32'b0,
        wstrb: 4'b0000
    };

    // 发起请求前已确认 IF/ID FIFO 有空位，且同一时刻最多一笔在途，因此响应恒可接收
    assign ibus_rsp_ready = 1'b1;

    wire l1_pending_match = l1_valid_i && has_pending && !killed_q && !flush_i;

    assign l1_correction_valid_o  = l1_pending_match &&
                                    (l1_pred_taken_i != pending_pred_taken_q);
    assign l1_correction_target_o = l1_pred_taken_i
                                  ? l1_pred_target_i
                                  : pending_fallthrough_q;

    always_comb begin
        merged_meta       = pending_meta_q;
        merged_pred_taken = pending_pred_taken_q;
        if (l1_pending_match) begin
            merged_meta.pred_target      = l1_pred_target_i;
            merged_meta.local_pht_state  = l1_local_pht_state_i;
            merged_meta.global_pht_state = l1_global_pht_state_i;
            merged_meta.chooser_state    = l1_chooser_state_i;
            merged_meta.local_pht_idx    = l1_local_pht_idx_i;
            merged_meta.global_pht_idx   = l1_global_pht_idx_i;
            merged_meta.chooser_idx      = l1_chooser_idx_i;
            merged_pred_taken            = l1_pred_taken_i;
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            req_locked_q <= 1'b0;
            in_flight_q  <= 1'b0;
            killed_q     <= 1'b0;
        end else if (issue_o) begin
            killed_q     <= 1'b0;
            req_locked_q <= !ibus_req_ready;
            in_flight_q  <=  ibus_req_ready;
        end else if (req_locked_q) begin
            if (flush_i)
                killed_q <= 1'b1;
            if (ibus_req_ready) begin
                req_locked_q <= 1'b0;
                in_flight_q  <= 1'b1;
            end
        end else if (in_flight_q) begin
            if (ibus_rsp_valid) begin
                in_flight_q <= 1'b0;
                killed_q    <= 1'b0;
            end else if (flush_i) begin
                killed_q    <= 1'b1;
            end
        end
    end

    always_ff @(posedge clk) begin
        if (issue_o) begin
            pending_meta_q                  <= '0;
            pending_meta_q.pc               <= req_pc_i;
            pending_meta_q.pred_target      <= req_pred_target_i;
            pending_meta_q.local_pht_state  <= req_local_pht_state_i;
            pending_meta_q.global_pht_state <= req_global_pht_state_i;
            pending_meta_q.chooser_state    <= req_chooser_state_i;
            pending_meta_q.local_pht_idx    <= req_local_pht_idx_i;
            pending_meta_q.global_pht_idx   <= req_global_pht_idx_i;
            pending_meta_q.chooser_idx      <= req_chooser_idx_i;
            pending_pred_taken_q            <= req_pred_taken_i;
            pending_fallthrough_q           <= req_pc_i + 32'd4;
        end else if (l1_pending_match) begin
            pending_meta_q       <= merged_meta;
            pending_pred_taken_q <= merged_pred_taken;
        end
    end

    assign rsp_valid_o      = in_flight_q && ibus_rsp_valid && !killed_q && !flush_i;
    assign rsp_pred_taken_o = merged_pred_taken;

    always_comb begin
        rsp_data_o           = merged_meta;
        rsp_data_o.instr     = ibus_rsp.rdata;
        rsp_data_o.fetch_err = ibus_rsp.err;
    end

    always_ff @(posedge clk) begin
        if (!rst && l1_pending_match) begin
            assert (l1_pc_i == pending_meta_q.pc)
                else $fatal(1, "IF/L1 token misalignment: pending_pc=%08h l1_pc=%08h",
                            pending_meta_q.pc, l1_pc_i);
        end
    end

endmodule
