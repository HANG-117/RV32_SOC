module ex2_stage
    import cpu_ex_pkg::*;
    import cpu_csr_pkg::*;
(
    input  logic          clk,
    input  logic          rst,
    input  logic          flush_i,

    input  ex1_ex2_data_t data_i,
    input  ex1_ex2_ctrl_t ctrl_i,
    input  logic          valid_i,

    output ex_mem_data_t  data_o,
    output ex_mem_ctrl_t  ctrl_o,

    output logic          fast_bypass_valid_o,
    output logic [31:0]   fast_bypass_value_o,

    input  logic          downstream_allowin_i,
    output logic          allowin_o,
    output logic          result_valid_o
);

    logic [31:0] alu_addsub_result;
    logic [31:0] alu_compare_result;
    logic [31:0] alu_logic_result;
    logic [31:0] alu_shift_result;

    logic        ex_mispredict;
    logic [31:0] ex_recovery_pc;
    logic        ex_actual_taken;
    logic [31:0] ex_actual_target;

    logic [31:0] mul_result;
    logic [31:0] div_result;
    logic        mul_valid_out;
    logic        div_valid_out;

    logic [31:0] csr_src;
    logic [31:0] csr_wdata;
    logic        csr_write;
    logic [31:0] lsu_addr_fast;

    alu u_alu (
        .alu_op         (ctrl_i.alu_op),
        .alu_a          (data_i.alu_a),
        .alu_b          (data_i.alu_b),
        .addsub_result  (alu_addsub_result),
        .compare_result (alu_compare_result),
        .logic_result   (alu_logic_result),
        .shift_result   (alu_shift_result)
    );

    assign lsu_addr_fast = data_i.alu_a + data_i.alu_b;

    mul u_mul (
        .clk          (clk),
        .rst          (rst),
        .cancel_i     (flush_i),
        .valid_i      (valid_i && ctrl_i.mul),
        .ready_i      (downstream_allowin_i),
        .rs1_val_i    (data_i.rs1_val),
        .rs2_val_i    (data_i.rs2_val),
        .rs1_signed_i (ctrl_i.mul_rs1_sign),
        .rs2_signed_i (ctrl_i.mul_rs2_sign),
        .sel_high_i   (ctrl_i.mul_sel_hign),
        .valid_o      (mul_valid_out),
        .result_o     (mul_result)
    );

    div u_div (
        .clk         (clk),
        .rst         (rst),
        .cancel_i    (flush_i),
        .valid_i     (valid_i && ctrl_i.div),
        .ready_i     (downstream_allowin_i),
        .dividend_i  (data_i.rs1_val),
        .divisor_i   (data_i.rs2_val),
        .is_signed_i (ctrl_i.div_signed),
        .is_rem_i    (ctrl_i.div_rem),
        .valid_o     (div_valid_out),
        .result_o    (div_result)
    );

    assign result_valid_o = valid_i &&
                            (!ctrl_i.mul || mul_valid_out) &&
                            (!ctrl_i.div || div_valid_out);
    assign allowin_o      = !valid_i || (result_valid_o && downstream_allowin_i);

    jump_check u_jump_check (
        .valid_i         (valid_i),
        .rs1_val_i       (data_i.rs1_val),
        .rs2_val_i       (data_i.rs2_val),
        .imm_i           (data_i.imm),
        .branch_target_i (data_i.branch_target),
        .pred_target_i   (data_i.pred_target),
        .pc_plus4_i      (data_i.pc_plus4),
        .branch_i        (ctrl_i.branch),
        .jump_i          (ctrl_i.jump),
        .jump_base_rs1_i (ctrl_i.jump_base_rs1),
        .br_type_i       (ctrl_i.br_type),
        .pred_taken_i    (ctrl_i.pred_taken),
        .mispredict      (ex_mispredict),
        .recovery_pc     (ex_recovery_pc),
        .actual_taken    (ex_actual_taken),
        .actual_target   (ex_actual_target)
    );

    always_comb begin
        csr_src   = ctrl_i.csr_op[2] ? {27'b0, data_i.instr[19:15]} : data_i.rs1_val;
        csr_wdata = 32'b0;
        csr_write = 1'b0;

        if (valid_i && ctrl_i.csr && !data_i.csr_illegal_shadow && !ctrl_i.exc_valid) begin
            unique case (ctrl_i.csr_op)
                CSR_OP_RW,
                CSR_OP_RWI: begin
                    csr_wdata = csr_src;
                    csr_write = 1'b1;
                end
                CSR_OP_RS,
                CSR_OP_RSI: begin
                    csr_wdata = data_i.csr_rdata_shadow | csr_src;
                    csr_write = (csr_src != 32'b0);
                end
                CSR_OP_RC,
                CSR_OP_RCI: begin
                    csr_wdata = data_i.csr_rdata_shadow & ~csr_src;
                    csr_write = (csr_src != 32'b0);
                end
                default: ;
            endcase
        end
    end

    assign data_o.local_pht_state  = data_i.local_pht_state;
    assign data_o.global_pht_state = data_i.global_pht_state;
    assign data_o.chooser_state    = data_i.chooser_state;
    assign data_o.local_pht_idx    = data_i.local_pht_idx;
    assign data_o.global_pht_idx   = data_i.global_pht_idx;
    assign data_o.chooser_idx      = data_i.chooser_idx;
    assign data_o.pc               = data_i.pc;
    assign data_o.instr            = data_i.instr;
    assign data_o.rd               = data_i.rd;
    assign data_o.alu_result       = lsu_addr_fast;
    assign data_o.rs2_val          = data_i.rs2_val;
    assign data_o.addr_offset      = lsu_addr_fast[1:0];
    assign data_o.pc_plus4         = data_i.pc_plus4;

    always_comb begin
        unique case (ctrl_i.fwd_kind)
            FWD_KIND_ADD_SUB: fast_bypass_value_o = alu_addsub_result;
            FWD_KIND_COMPARE: fast_bypass_value_o = alu_compare_result;
            FWD_KIND_LOGIC:   fast_bypass_value_o = alu_logic_result;
            FWD_KIND_SHIFT:   fast_bypass_value_o = alu_shift_result;
            FWD_KIND_LUI:     fast_bypass_value_o = data_i.alu_b;
            FWD_KIND_PC4:     fast_bypass_value_o = data_i.pc_plus4;
            default:          fast_bypass_value_o = 32'd0;
        endcase
    end

    always_comb begin
        unique case (ctrl_i.fwd_kind)
            FWD_KIND_ADD_SUB,
            FWD_KIND_COMPARE,
            FWD_KIND_LOGIC,
            FWD_KIND_SHIFT,
            FWD_KIND_LUI,
            FWD_KIND_PC4: fast_bypass_valid_o = valid_i;
            default:      fast_bypass_valid_o = 1'b0;
        endcase
    end

    always_comb begin
        data_o.bypass_valid = fast_bypass_valid_o;
        data_o.bypass_value = fast_bypass_value_o;

        if (valid_i && ctrl_i.rd_valid && !ctrl_i.exc_valid) begin
            if (ctrl_i.mul) begin
                data_o.bypass_valid = mul_valid_out;
                data_o.bypass_value = mul_result;
            end else if (ctrl_i.div) begin
                data_o.bypass_valid = div_valid_out;
                data_o.bypass_value = div_result;
            end else if (ctrl_i.csr) begin
                data_o.bypass_valid = !data_i.csr_illegal_shadow;
                data_o.bypass_value = data_i.csr_rdata_shadow;
            end
        end
    end

    assign data_o.actual_taken  = ex_actual_taken;
    assign data_o.actual_target = ex_actual_target;
    assign data_o.mispredict    = ex_mispredict;
    assign data_o.recovery_pc   = ex_recovery_pc;
    assign data_o.csr_addr      = data_i.csr_addr;
    assign data_o.csr_wdata     = csr_wdata;

    assign ctrl_o.load         = ctrl_i.load;
    assign ctrl_o.store        = ctrl_i.store;
    assign ctrl_o.branch       = ctrl_i.branch;
    assign ctrl_o.rd_valid     = ctrl_i.rd_valid;
    assign ctrl_o.jump         = ctrl_i.jump;
    assign ctrl_o.mem_unsigned = ctrl_i.mem_unsigned;
    assign ctrl_o.mem_size     = ctrl_i.mem_size;
    assign ctrl_o.csr          = ctrl_i.csr;
    assign ctrl_o.csr_write    = csr_write;
    assign ctrl_o.sys_mret     = ctrl_i.sys_mret;

    always_comb begin
        ctrl_o.exc_valid = ctrl_i.exc_valid;
        ctrl_o.exc_cause = ctrl_i.exc_cause;
        ctrl_o.exc_tval  = 32'b0;

        if (ctrl_i.exc_valid) begin
            if (ctrl_i.exc_cause == CAUSE_ILLEGAL_INSN)
                ctrl_o.exc_tval = data_i.instr;
            else if (ctrl_i.exc_cause == CAUSE_FETCH_ACCESS)
                ctrl_o.exc_tval = data_i.pc;
        end else if (valid_i && ctrl_i.csr && data_i.csr_illegal_shadow) begin
            ctrl_o.exc_valid = 1'b1;
            ctrl_o.exc_cause = CAUSE_ILLEGAL_INSN;
            ctrl_o.exc_tval  = data_i.instr;
        end
    end

endmodule
