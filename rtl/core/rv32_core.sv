// =============================================================================
// rv32_core —— RV32IM_Zicsr 六级流水线核心（IF / ID / EX1 / EX2 / MEM / WB）
// =============================================================================
module rv32_core
    import bus_pkg::*;
    import cpu_csr_pkg::*;
    import cpu_if_pkg::*;
    import cpu_id_pkg::*;
    import cpu_ex_pkg::*;
    import cpu_mem_pkg::*;
#(
    parameter logic [31:0] RESET_PC = 32'h8000_0000
) (
    input  logic        clk,
    input  logic        rst,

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

    // 提交信息（供差分测试和 trace 使用）
    output logic        commit_valid_o,
    output logic [31:0] commit_pc_o,
    output logic [31:0] commit_inst_o,
    output logic        commit_rd_we_o,
    output logic [4:0]  commit_rd_o,
    output logic [31:0] commit_rd_wdata_o,
    output logic        commit_trap_o
);

    // ------------------------------------------------------------------ IF
    logic [31:0] pc_curr;
    logic        if_issue;
    logic        if_rsp_valid;
    logic        if_rsp_pending;
    logic        if_rsp_pred_taken;
    if_id_data_t if_rsp_data;

    logic        if_id_request_ready;
    logic        if_id_valid;
    logic        if_id_pred_taken;
    if_id_data_t if_id_data;

    logic        if_pred_taken;
    logic [31:0] if_pred_target;
    logic  [1:0] if_local_pht_state;
    logic  [1:0] if_global_pht_state;
    logic  [1:0] if_chooser_state;
    logic  [7:0] if_local_pht_idx;
    logic  [7:0] if_global_pht_idx;
    logic  [7:0] if_chooser_idx;

    logic        bp_l1_valid;
    logic [31:0] bp_l1_pc;
    logic        bp_l1_pred_taken;
    logic [31:0] bp_l1_pred_target;
    logic  [1:0] bp_l1_local_pht_state;
    logic  [1:0] bp_l1_global_pht_state;
    logic  [1:0] bp_l1_chooser_state;
    logic  [7:0] bp_l1_local_pht_idx;
    logic  [7:0] bp_l1_global_pht_idx;
    logic  [7:0] bp_l1_chooser_idx;
    logic        bp_l1_correction_valid;
    logic [31:0] bp_l1_correction_target;

    // ------------------------------------------------------------------ ID
    id_ex_data_t id_data, id_ex_data;
    id_ex_ctrl_t id_ctrl, id_ex_ctrl;
    logic        id_ex_valid;
    logic        id_allowin;
    logic        id_issue_valid;
    logic [31:0] reg_rdata1, reg_rdata2;

    // ------------------------------------------------------------------ EX1 / EX2
    ex1_ex2_data_t ex1_data, ex1_ex2_data;
    ex1_ex2_ctrl_t ex1_ctrl, ex1_ex2_ctrl;
    logic          ex1_ex2_valid;
    logic          ex1_allowin;
    logic          ex1_result_valid;

    ex_mem_data_t  ex_data, ex_mem_data;
    ex_mem_ctrl_t  ex_ctrl, ex_mem_ctrl;
    logic          ex_mem_valid;
    logic          ex2_allowin;
    logic          ex2_result_valid;
    logic          ex2_fast_bypass_valid;
    logic [31:0]   ex2_fast_bypass_value;
    wire           ex2_csr_resident = ex1_ex2_valid && ex1_ex2_ctrl.csr;

    // ------------------------------------------------------------------ MEM / WB
    mem_wb_data_t mem_data, mem_wb_data;
    mem_wb_ctrl_t mem_ctrl, mem_wb_ctrl;
    logic         mem_wb_valid;
    logic         mem_allowin;
    logic         mem_result_valid;
    logic         mem_result_forward_valid;
    logic [31:0]  mem_load_rdata_forward;
    wire          mem_wb_ready = 1'b1;

    logic [4:0]  wb_rd_addr;
    logic        wb_rd_wen;
    logic [31:0] wb_rd_wdata;

    // ------------------------------------------------------------------ CSR / Trap / Redirect
    logic [31:0] csr_rdata_raw;
    logic [31:0] csr_rdata_ex1;
    logic        csr_illegal_raw;
    logic [31:0] mtvec;
    logic [31:0] mepc;
    logic        irq_pending;
    logic [31:0] irq_cause;
    logic  [1:0] current_priv;

    logic        trap_enter;
    logic        trap_is_irq;
    logic [31:0] trap_pc;
    logic [31:0] trap_cause;
    logic [31:0] trap_tval;
    logic        trap_mret;
    logic        trap_redirect_valid;
    logic [31:0] trap_redirect_pc;
    logic        trap_flush;

    wire commit_en = mem_wb_valid;

    wire trap_kill_younger = commit_en &&
                             (mem_wb_ctrl.exc_valid ||
                              mem_wb_ctrl.sys_mret  ||
                              irq_pending);

    wire mem_branch_fire = ex_mem_valid &&
                           (ex_mem_ctrl.branch || ex_mem_ctrl.jump) &&
                           !ex_mem_ctrl.exc_valid && !trap_flush;
    wire mem_mispredict  = mem_branch_fire && ex_mem_data.mispredict;

    logic        redirect_valid;
    logic [31:0] redirect_target;

    always_comb begin
        redirect_valid  = 1'b0;
        redirect_target = 32'b0;
        if (trap_redirect_valid) begin
            redirect_valid  = 1'b1;
            redirect_target = trap_redirect_pc;
        end else if (mem_mispredict) begin
            redirect_valid  = 1'b1;
            redirect_target = ex_mem_data.recovery_pc;
        end
    end

    wire        pc_redirect_valid  = redirect_valid || bp_l1_correction_valid;
    wire [31:0] pc_redirect_target = redirect_valid ? redirect_target : bp_l1_correction_target;
    wire        front_flush        = redirect_valid || trap_flush;

    // CSR 旁路（EX/MEM、MEM/WB 尚未写回的 CSR 值前递到 EX1）
    always_comb begin
        csr_rdata_ex1 = csr_rdata_raw;
        if (id_ex_valid && id_ex_ctrl.csr &&
            ex_mem_valid && ex_mem_ctrl.csr_write &&
            (ex_mem_data.csr_addr == id_ex_data.csr_addr) &&
            (id_ex_data.csr_addr != CSR_SATP)) begin
            csr_rdata_ex1 = ex_mem_data.csr_wdata;
        end else if (id_ex_valid && id_ex_ctrl.csr &&
                     mem_wb_valid && mem_wb_ctrl.csr_write &&
                     (mem_wb_data.csr_addr == id_ex_data.csr_addr) &&
                     (id_ex_data.csr_addr != CSR_SATP)) begin
            csr_rdata_ex1 = mem_wb_data.csr_wdata;
        end
    end

    // ------------------------------------------------------------------ 模块例化
    csr_file u_csr_file (
        .clk            (clk),
        .rst            (rst),
        .csr_raddr_i    (id_ex_data.csr_addr),
        .csr_rdata_o    (csr_rdata_raw),
        .csr_illegal_o  (csr_illegal_raw),
        .csr_we_i       (commit_en && mem_wb_ctrl.csr && mem_wb_ctrl.csr_write && !mem_wb_ctrl.exc_valid),
        .csr_waddr_i    (mem_wb_data.csr_addr),
        .csr_wdata_i    (mem_wb_data.csr_wdata),
        .trap_enter_i   (trap_enter),
        .trap_is_irq_i  (trap_is_irq),
        .trap_pc_i      (trap_pc),
        .trap_cause_i   (trap_cause),
        .trap_tval_i    (trap_tval),
        .mret_i         (trap_mret),
        .commit_i       (commit_en && !mem_wb_ctrl.exc_valid && !mem_wb_ctrl.sys_mret),
        .msip_i         (irq_soft_i),
        .mtip_i         (irq_timer_i),
        .meip_i         (irq_ext_i),
        .time_counter_i (mtime_i),
        .mtvec_o        (mtvec),
        .mepc_o         (mepc),
        .irq_pending_o  (irq_pending),
        .irq_cause_o    (irq_cause),
        .current_priv_o (current_priv)
    );

    trap_ctrl u_trap_ctrl (
        .commit_valid_i   (commit_en),
        .commit_pc_i      (mem_wb_data.pc),
        .commit_next_pc_i (mem_wb_data.next_pc),
        .exc_valid_i      (mem_wb_ctrl.exc_valid),
        .exc_cause_i      (mem_wb_ctrl.exc_cause),
        .exc_tval_i       (mem_wb_ctrl.exc_tval),
        .sys_mret_i       (mem_wb_ctrl.sys_mret),
        .irq_pending_i    (irq_pending),
        .irq_cause_i      (irq_cause),
        .mtvec_i          (mtvec),
        .mepc_i           (mepc),
        .trap_enter_o     (trap_enter),
        .trap_is_irq_o    (trap_is_irq),
        .trap_pc_o        (trap_pc),
        .trap_cause_o     (trap_cause),
        .trap_tval_o      (trap_tval),
        .mret_o           (trap_mret),
        .redirect_valid_o (trap_redirect_valid),
        .redirect_pc_o    (trap_redirect_pc),
        .flush_o          (trap_flush)
    );

    pc_reg #(.RESET_PC(RESET_PC)) u_pc_reg (
        .clk               (clk),
        .rst               (rst),
        .stall_i           (!if_issue),
        .redirect_valid_i  (pc_redirect_valid),
        .redirect_target_i (pc_redirect_target),
        .if_pred_taken_i   (if_pred_taken),
        .if_pred_target_i  (if_pred_target),
        .pc_curr_o         (pc_curr)
    );

    if_stage u_if_stage (
        .clk                    (clk),
        .rst                    (rst),
        .flush_i                (front_flush),
        .fetch_ready_i          (if_id_request_ready),
        .req_pc_i               (pc_curr),
        .req_pred_taken_i       (if_pred_taken),
        .req_pred_target_i      (if_pred_target),
        .req_local_pht_state_i  (if_local_pht_state),
        .req_global_pht_state_i (if_global_pht_state),
        .req_chooser_state_i    (if_chooser_state),
        .req_local_pht_idx_i    (if_local_pht_idx),
        .req_global_pht_idx_i   (if_global_pht_idx),
        .req_chooser_idx_i      (if_chooser_idx),
        .l1_valid_i             (bp_l1_valid),
        .l1_pc_i                (bp_l1_pc),
        .l1_pred_taken_i        (bp_l1_pred_taken),
        .l1_pred_target_i       (bp_l1_pred_target),
        .l1_local_pht_state_i   (bp_l1_local_pht_state),
        .l1_global_pht_state_i  (bp_l1_global_pht_state),
        .l1_chooser_state_i     (bp_l1_chooser_state),
        .l1_local_pht_idx_i     (bp_l1_local_pht_idx),
        .l1_global_pht_idx_i    (bp_l1_global_pht_idx),
        .l1_chooser_idx_i       (bp_l1_chooser_idx),
        .ibus_req_valid         (ibus_req_valid),
        .ibus_req_ready         (ibus_req_ready),
        .ibus_req               (ibus_req),
        .ibus_rsp_valid         (ibus_rsp_valid),
        .ibus_rsp_ready         (ibus_rsp_ready),
        .ibus_rsp               (ibus_rsp),
        .issue_o                (if_issue),
        .rsp_valid_o            (if_rsp_valid),
        .rsp_pending_o          (if_rsp_pending),
        .rsp_pred_taken_o       (if_rsp_pred_taken),
        .rsp_data_o             (if_rsp_data),
        .l1_correction_valid_o  (bp_l1_correction_valid),
        .l1_correction_target_o (bp_l1_correction_target)
    );

    if_id_reg u_if_id_reg (
        .clk                   (clk),
        .rst                   (rst),
        .stall_i               (1'b0),
        .consume_i             (id_allowin),
        .flush_i               (front_flush),
        .if_data_i             (if_rsp_data),
        .if_pred_taken_i       (if_rsp_pred_taken),
        .fetch_valid_i         (if_rsp_valid),
        .fetch_pending_i       (if_rsp_pending),
        .fetch_request_ready_o (if_id_request_ready),
        .if_id_valid_o         (if_id_valid),
        .if_id_data_o          (if_id_data),
        .if_pred_taken_o       (if_id_pred_taken)
    );

    id_stage u_id_stage (
        .data_i                     (if_id_data),
        .reg_rdata1_i               (reg_rdata1),
        .reg_rdata2_i               (reg_rdata2),
        .if_id_pred_taken_i         (if_id_pred_taken),
        .current_priv_i             (current_priv),
        .if_id_valid_i              (if_id_valid),
        .ex1_ready_i                (ex1_allowin),
        .id_ex_valid_i              (id_ex_valid),
        .id_ex_rd_i                 (id_ex_data.rd),
        .id_ex_rd_valid_i           (id_ex_ctrl.rd_valid),
        .id_ex_load_i               (id_ex_ctrl.load),
        .id_ex_mul_i                (id_ex_ctrl.mul),
        .id_ex_div_i                (id_ex_ctrl.div),
        .id_ex_csr_i                (id_ex_ctrl.csr),
        .ex1_ex2_valid_i            (ex1_ex2_valid),
        .ex1_ex2_rd_i               (ex1_ex2_data.rd),
        .ex1_ex2_rd_valid_i         (ex1_ex2_ctrl.rd_valid),
        .ex1_ex2_load_i             (ex1_ex2_ctrl.load),
        .ex1_ex2_mul_i              (ex1_ex2_ctrl.mul),
        .ex1_ex2_div_i              (ex1_ex2_ctrl.div),
        .ex1_ex2_csr_i              (ex1_ex2_ctrl.csr),
        .ex1_ex2_late_bypassable_i  (ex2_allowin && ex2_result_valid),
        .id_data_o                  (id_data),
        .id_ctrl_o                  (id_ctrl),
        .allowin_o                  (id_allowin),
        .issue_valid_o              (id_issue_valid)
    );

    id_ex_reg u_id_ex_reg (
        .clk           (clk),
        .rst           (rst),
        .ex1_allowin_i (ex1_allowin),
        .redirect_i    (redirect_valid),
        .trap_flush_i  (trap_flush),
        .valid_i       (id_issue_valid),
        .wb_wen_i      (wb_rd_wen),
        .wb_rd_i       (wb_rd_addr),
        .wb_wdata_i    (wb_rd_wdata),
        .id_data_i     (id_data),
        .id_ctrl_i     (id_ctrl),
        .valid_o       (id_ex_valid),
        .id_ex_data_o  (id_ex_data),
        .id_ex_ctrl_o  (id_ex_ctrl)
    );

    ex1_stage u_ex1_stage (
        .valid_i                       (id_ex_valid),
        .data_i                        (id_ex_data),
        .ctrl_i                        (id_ex_ctrl),
        .fwd_ex2_valid_i               (ex1_ex2_valid),
        .fwd_ex2_load_i                (ex1_ex2_ctrl.load),
        .fwd_ex2_rd_valid_i            (ex1_ex2_ctrl.rd_valid),
        .fwd_ex2_rd_i                  (ex1_ex2_data.rd),
        .fwd_ex2_csr_resident_i        (ex2_csr_resident),
        .fwd_ex2_bypass_valid_i        (ex2_fast_bypass_valid),
        .fwd_ex2_bypass_value_i        (ex2_fast_bypass_value),
        .fwd_ex_mem_valid_i            (ex_mem_valid),
        .fwd_ex_mem_load_i             (ex_mem_ctrl.load),
        .fwd_ex_mem_rd_valid_i         (ex_mem_ctrl.rd_valid),
        .fwd_ex_mem_rd_i               (ex_mem_data.rd),
        .fwd_ex_mem_bypass_valid_i     (ex_mem_data.bypass_valid),
        .fwd_ex_mem_bypass_value_i     (ex_mem_data.bypass_value),
        .fwd_ex_mem_result_valid_i     (mem_result_forward_valid),
        .fwd_ex_mem_load_rdata_i       (mem_load_rdata_forward),
        .fwd_ex_mem_load_addr_offset_i (ex_mem_data.addr_offset),
        .fwd_ex_mem_mem_size_i         (ex_mem_ctrl.mem_size),
        .fwd_ex_mem_mem_unsigned_i     (ex_mem_ctrl.mem_unsigned),
        .fwd_mem_wb_valid_i            (mem_wb_valid),
        .fwd_mem_wb_rd_valid_i         (mem_wb_ctrl.rd_valid),
        .fwd_mem_wb_rd_i               (mem_wb_data.rd),
        .wb_wdata_i                    (wb_rd_wdata),
        .csr_rdata_i                   (csr_rdata_ex1),
        .csr_illegal_i                 (csr_illegal_raw),
        .ex2_allowin_i                 (ex2_allowin),
        .allowin_o                     (ex1_allowin),
        .result_valid_o                (ex1_result_valid),
        .data_o                        (ex1_data),
        .ctrl_o                        (ex1_ctrl)
    );

    ex1_ex2_reg u_ex1_ex2_reg (
        .clk           (clk),
        .rst           (rst),
        .ex2_allowin_i (ex2_allowin),
        .redirect_i    (redirect_valid),
        .trap_flush_i  (trap_flush),
        .valid_i       (ex1_result_valid),
        .data_i        (ex1_data),
        .ctrl_i        (ex1_ctrl),
        .valid_o       (ex1_ex2_valid),
        .data_o        (ex1_ex2_data),
        .ctrl_o        (ex1_ex2_ctrl)
    );

    ex2_stage u_ex2_stage (
        .clk                  (clk),
        .rst                  (rst),
        .flush_i              (front_flush),
        .data_i               (ex1_ex2_data),
        .ctrl_i               (ex1_ex2_ctrl),
        .valid_i              (ex1_ex2_valid),
        .data_o               (ex_data),
        .ctrl_o               (ex_ctrl),
        .fast_bypass_valid_o  (ex2_fast_bypass_valid),
        .fast_bypass_value_o  (ex2_fast_bypass_value),
        .downstream_allowin_i (mem_allowin),
        .allowin_o            (ex2_allowin),
        .result_valid_o       (ex2_result_valid)
    );

    ex_mem_reg u_ex_mem_reg (
        .clk           (clk),
        .rst           (rst),
        .mem_allowin_i (mem_allowin),
        .redirect_i    (redirect_valid),
        .trap_flush_i  (trap_flush),
        .valid_i       (ex2_result_valid),
        .valid_o       (ex_mem_valid),
        .data_i        (ex_data),
        .ctrl_i        (ex_ctrl),
        .data_o        (ex_mem_data),
        .ctrl_o        (ex_mem_ctrl)
    );

    mem_stage u_mem_stage (
        .clk                    (clk),
        .rst                    (rst),
        .ex_mem_valid_i         (ex_mem_valid),
        .request_enable_i       (!trap_kill_younger),
        .downstream_ready_i     (mem_wb_ready),
        .data_i                 (ex_mem_data),
        .ctrl_i                 (ex_mem_ctrl),
        .dbus_req_valid         (dbus_req_valid),
        .dbus_req_ready         (dbus_req_ready),
        .dbus_req               (dbus_req),
        .dbus_rsp_valid         (dbus_rsp_valid),
        .dbus_rsp_ready         (dbus_rsp_ready),
        .dbus_rsp               (dbus_rsp),
        .data_o                 (mem_data),
        .ctrl_o                 (mem_ctrl),
        .result_valid_o         (mem_result_valid),
        .result_forward_valid_o (mem_result_forward_valid),
        .load_rdata_forward_o   (mem_load_rdata_forward),
        .allowin_o              (mem_allowin)
    );

    mem_wb_reg u_mem_wb_reg (
        .clk          (clk),
        .rst          (rst),
        .trap_flush_i (trap_flush),
        .valid_i      (mem_result_valid),
        .valid_o      (mem_wb_valid),
        .data_i       (mem_data),
        .ctrl_i       (mem_ctrl),
        .data_o       (mem_wb_data),
        .ctrl_o       (mem_wb_ctrl)
    );

    wbu u_wbu (
        .wb_rd_i        (mem_wb_data.rd),
        .wb_rd_valid_i  (mem_wb_ctrl.rd_valid),
        .wb_value_i     (mem_wb_data.wb_value),
        .mem_wb_valid_i (commit_en && !mem_wb_ctrl.exc_valid),
        .reg_rd_addr_o  (wb_rd_addr),
        .reg_rd_wen_o   (wb_rd_wen),
        .reg_rd_wdata_o (wb_rd_wdata)
    );

    regfile u_regfile (
        .clk           (clk),
        .reg_rd_wen    (wb_rd_wen),
        .reg_rd_addr   (wb_rd_addr),
        .reg_rs1_addr  (id_data.rs1),
        .reg_rs2_addr  (id_data.rs2),
        .reg_rd_wdata  (wb_rd_wdata),
        .reg_rs1_rdata (reg_rdata1),
        .reg_rs2_rdata (reg_rdata2)
    );

    branch_predictor u_bp (
        .clk                        (clk),
        .rst                        (rst),
        .if_pc_i                    (pc_curr),
        .if_req_fire_i              (if_issue),
        .pred_taken_o               (if_pred_taken),
        .pred_target_o              (if_pred_target),
        .if_local_pht_state_o       (if_local_pht_state),
        .if_global_pht_state_o      (if_global_pht_state),
        .if_chooser_state_o         (if_chooser_state),
        .if_local_pht_idx_o         (if_local_pht_idx),
        .if_global_pht_idx_o        (if_global_pht_idx),
        .if_chooser_idx_o           (if_chooser_idx),
        .l1_valid_o                 (bp_l1_valid),
        .l1_pc_o                    (bp_l1_pc),
        .l1_pred_taken_o            (bp_l1_pred_taken),
        .l1_pred_target_o           (bp_l1_pred_target),
        .l1_local_pht_state_o       (bp_l1_local_pht_state),
        .l1_global_pht_state_o      (bp_l1_global_pht_state),
        .l1_chooser_state_o         (bp_l1_chooser_state),
        .l1_local_pht_idx_o         (bp_l1_local_pht_idx),
        .l1_global_pht_idx_o        (bp_l1_global_pht_idx),
        .l1_chooser_idx_o           (bp_l1_chooser_idx),
        .mem_pc_i                   (ex_mem_data.pc),
        .mem_is_branch_i            (mem_branch_fire),
        .mem_is_jump_i              (ex_mem_ctrl.jump),
        .mem_actual_taken_i         (ex_mem_data.actual_taken),
        .mem_actual_target_i        (ex_mem_data.actual_target),
        .mem_old_local_pht_state_i  (ex_mem_data.local_pht_state),
        .mem_old_global_pht_state_i (ex_mem_data.global_pht_state),
        .mem_old_chooser_state_i    (ex_mem_data.chooser_state),
        .mem_old_local_pht_idx_i    (ex_mem_data.local_pht_idx),
        .mem_old_global_pht_idx_i   (ex_mem_data.global_pht_idx),
        .mem_old_chooser_idx_i      (ex_mem_data.chooser_idx)
    );

    // ------------------------------------------------------------------ 提交输出
    assign commit_valid_o    = commit_en;
    assign commit_pc_o       = mem_wb_data.pc;
    assign commit_inst_o     = mem_wb_data.instr;
    assign commit_rd_we_o    = wb_rd_wen;
    assign commit_rd_o       = wb_rd_addr;
    assign commit_rd_wdata_o = wb_rd_wdata;
    assign commit_trap_o     = trap_enter;

endmodule
