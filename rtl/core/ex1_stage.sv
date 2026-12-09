module ex1_stage
    import cpu_id_pkg::*;
    import cpu_ex_pkg::*;
(
    input  logic          valid_i,
    input  id_ex_data_t   data_i,
    input  id_ex_ctrl_t   ctrl_i,

    // EX2 前递与相关
    input  logic          fwd_ex2_valid_i,
    input  logic          fwd_ex2_load_i,
    input  logic          fwd_ex2_rd_valid_i,
    input  logic [4:0]    fwd_ex2_rd_i,
    input  logic          fwd_ex2_csr_resident_i,
    input  logic          fwd_ex2_bypass_valid_i,
    input  logic [31:0]   fwd_ex2_bypass_value_i,

    // EX/MEM 前递与相关
    input  logic          fwd_ex_mem_valid_i,
    input  logic          fwd_ex_mem_load_i,
    input  logic          fwd_ex_mem_rd_valid_i,
    input  logic [4:0]    fwd_ex_mem_rd_i,
    input  logic          fwd_ex_mem_bypass_valid_i,
    input  logic [31:0]   fwd_ex_mem_bypass_value_i,
    input  logic          fwd_ex_mem_result_valid_i,
    input  logic [31:0]   fwd_ex_mem_load_rdata_i,
    input  logic [1:0]    fwd_ex_mem_load_addr_offset_i,
    input  logic [1:0]    fwd_ex_mem_mem_size_i,
    input  logic          fwd_ex_mem_mem_unsigned_i,

    // MEM/WB 前递
    input  logic          fwd_mem_wb_valid_i,
    input  logic          fwd_mem_wb_rd_valid_i,
    input  logic [4:0]    fwd_mem_wb_rd_i,
    input  logic [31:0]   wb_wdata_i,

    // CSR 读取旁路
    input  logic [31:0]   csr_rdata_i,
    input  logic          csr_illegal_i,

    input  logic          ex2_allowin_i,
    output logic          allowin_o,
    output logic          result_valid_o,

    output ex1_ex2_data_t data_o,
    output ex1_ex2_ctrl_t ctrl_o
);

    logic [31:0] ex_rs1_val;
    logic [31:0] ex_rs2_val;
    logic [31:0] alu_a;
    logic [31:0] alu_b;
    fwd_kind_t   fwd_kind;

    // Load 在 EX2 尚未访存，消费者在 EX1 暂停一拍等待 Load 进入 MEM
    wire ex2_load_dependency = valid_i && fwd_ex2_valid_i &&
                               fwd_ex2_load_i && fwd_ex2_rd_valid_i &&
                               (fwd_ex2_rd_i != 5'd0) &&
                               ((ctrl_i.uses_rs1 && (fwd_ex2_rd_i == data_i.rs1)) ||
                                (ctrl_i.uses_rs2 && (fwd_ex2_rd_i == data_i.rs2)));
    wire ex2_load_wait = ex2_load_dependency;

    // Load 在 MEM 等待总线响应期间，消费者继续在 EX1 暂停，响应到达同拍直接前递
    wire ex_mem_load_dependency = valid_i && fwd_ex_mem_valid_i &&
                                  fwd_ex_mem_load_i && fwd_ex_mem_rd_valid_i &&
                                  (fwd_ex_mem_rd_i != 5'd0) &&
                                  ((ctrl_i.uses_rs1 && (fwd_ex_mem_rd_i == data_i.rs1)) ||
                                   (ctrl_i.uses_rs2 && (fwd_ex_mem_rd_i == data_i.rs2)));
    wire ex_mem_load_wait = ex_mem_load_dependency && !fwd_ex_mem_result_valid_i;

    // 相邻两条 CSR：后一条等前一条进入 EX/MEM 再采样新值
    wire csr_shadow_wait = valid_i && ctrl_i.csr && fwd_ex2_csr_resident_i;

    wire hold_ex1 = ex2_load_wait || ex_mem_load_wait || csr_shadow_wait;
    assign result_valid_o = valid_i && !hold_ex1;
    assign allowin_o      = !valid_i || (ex2_allowin_i && !hold_ex1);

    function automatic logic [31:0] format_load(
        input logic [31:0] raw_word,
        input logic [1:0]  addr_offset,
        input logic [1:0]  mem_size,
        input logic        mem_unsigned
    );
        logic [7:0]  selected_byte;
        logic [15:0] selected_half;
        unique case (addr_offset)
            2'd0: selected_byte = raw_word[7:0];
            2'd1: selected_byte = raw_word[15:8];
            2'd2: selected_byte = raw_word[23:16];
            default: selected_byte = raw_word[31:24];
        endcase
        selected_half = addr_offset[1] ? raw_word[31:16] : raw_word[15:0];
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

    wire [31:0] ex_mem_load_forward_val = format_load(
        fwd_ex_mem_load_rdata_i,
        fwd_ex_mem_load_addr_offset_i,
        fwd_ex_mem_mem_size_i,
        fwd_ex_mem_mem_unsigned_i
    );

    always_comb begin
        ex_rs1_val = data_i.rs1_val;
        ex_rs2_val = data_i.rs2_val;

        if (fwd_ex2_valid_i && fwd_ex2_bypass_valid_i &&
            (fwd_ex2_rd_i != 5'd0) && (fwd_ex2_rd_i == data_i.rs1))
            ex_rs1_val = fwd_ex2_bypass_value_i;
        else if (fwd_ex_mem_valid_i && fwd_ex_mem_bypass_valid_i &&
                 (fwd_ex_mem_rd_i != 5'd0) && (fwd_ex_mem_rd_i == data_i.rs1))
            ex_rs1_val = fwd_ex_mem_bypass_value_i;
        else if (fwd_ex_mem_valid_i && fwd_ex_mem_rd_valid_i &&
                 fwd_ex_mem_load_i && fwd_ex_mem_result_valid_i &&
                 (fwd_ex_mem_rd_i != 5'd0) && (fwd_ex_mem_rd_i == data_i.rs1))
            ex_rs1_val = ex_mem_load_forward_val;
        else if (fwd_mem_wb_valid_i && fwd_mem_wb_rd_valid_i &&
                 (fwd_mem_wb_rd_i != 5'd0) && (fwd_mem_wb_rd_i == data_i.rs1))
            ex_rs1_val = wb_wdata_i;

        if (fwd_ex2_valid_i && fwd_ex2_bypass_valid_i &&
            (fwd_ex2_rd_i != 5'd0) && (fwd_ex2_rd_i == data_i.rs2))
            ex_rs2_val = fwd_ex2_bypass_value_i;
        else if (fwd_ex_mem_valid_i && fwd_ex_mem_bypass_valid_i &&
                 (fwd_ex_mem_rd_i != 5'd0) && (fwd_ex_mem_rd_i == data_i.rs2))
            ex_rs2_val = fwd_ex_mem_bypass_value_i;
        else if (fwd_ex_mem_valid_i && fwd_ex_mem_rd_valid_i &&
                 fwd_ex_mem_load_i && fwd_ex_mem_result_valid_i &&
                 (fwd_ex_mem_rd_i != 5'd0) && (fwd_ex_mem_rd_i == data_i.rs2))
            ex_rs2_val = ex_mem_load_forward_val;
        else if (fwd_mem_wb_valid_i && fwd_mem_wb_rd_valid_i &&
                 (fwd_mem_wb_rd_i != 5'd0) && (fwd_mem_wb_rd_i == data_i.rs2))
            ex_rs2_val = wb_wdata_i;
    end

    always_comb begin
        alu_a = ctrl_i.alu_rs1_sel ? data_i.pc  : ex_rs1_val;
        alu_b = ctrl_i.alu_rs2_sel ? data_i.imm : ex_rs2_val;
    end

    always_comb begin
        fwd_kind = FWD_KIND_NONE;
        if (ctrl_i.rd_valid && !ctrl_i.exc_valid &&
            !ctrl_i.load && !ctrl_i.mul && !ctrl_i.div && !ctrl_i.csr) begin
            if (ctrl_i.jump)
                fwd_kind = FWD_KIND_PC4;
            else
                fwd_kind = fwd_kind_from_alu_op(ctrl_i.alu_op);
        end
    end

    assign data_o.local_pht_state    = data_i.local_pht_state;
    assign data_o.global_pht_state   = data_i.global_pht_state;
    assign data_o.chooser_state      = data_i.chooser_state;
    assign data_o.local_pht_idx      = data_i.local_pht_idx;
    assign data_o.global_pht_idx     = data_i.global_pht_idx;
    assign data_o.chooser_idx        = data_i.chooser_idx;
    assign data_o.pc                 = data_i.pc;
    assign data_o.instr              = data_i.instr;
    assign data_o.rd                 = data_i.rd;
    assign data_o.imm                = data_i.imm;
    assign data_o.rs1_val            = ex_rs1_val;
    assign data_o.rs2_val            = ex_rs2_val;
    assign data_o.alu_a              = alu_a;
    assign data_o.alu_b              = alu_b;
    assign data_o.pc_plus4           = data_i.pc_plus4;
    assign data_o.branch_target      = data_i.branch_target;
    assign data_o.pred_target        = data_i.pred_target;
    assign data_o.csr_addr           = data_i.csr_addr;
    assign data_o.csr_rdata_shadow   = csr_rdata_i;
    assign data_o.csr_illegal_shadow = csr_illegal_i;

    assign ctrl_o.load          = ctrl_i.load;
    assign ctrl_o.store         = ctrl_i.store;
    assign ctrl_o.branch        = ctrl_i.branch;
    assign ctrl_o.rd_valid      = ctrl_i.rd_valid;
    assign ctrl_o.jump          = ctrl_i.jump;
    assign ctrl_o.jump_base_rs1 = ctrl_i.jump_base_rs1;
    assign ctrl_o.mem_unsigned  = ctrl_i.mem_unsigned;
    assign ctrl_o.mem_size      = ctrl_i.mem_size;
    assign ctrl_o.br_type       = ctrl_i.br_type;
    assign ctrl_o.alu_op        = ctrl_i.alu_op;
    assign ctrl_o.fwd_kind      = fwd_kind;
    assign ctrl_o.pred_taken    = ctrl_i.pred_taken;
    assign ctrl_o.mul           = ctrl_i.mul;
    assign ctrl_o.mul_rs1_sign  = ctrl_i.mul_rs1_sign;
    assign ctrl_o.mul_rs2_sign  = ctrl_i.mul_rs2_sign;
    assign ctrl_o.mul_sel_hign  = ctrl_i.mul_sel_hign;
    assign ctrl_o.div           = ctrl_i.div;
    assign ctrl_o.div_signed    = ctrl_i.div_signed;
    assign ctrl_o.div_rem       = ctrl_i.div_rem;
    assign ctrl_o.csr           = ctrl_i.csr;
    assign ctrl_o.csr_op        = ctrl_i.csr_op;
    assign ctrl_o.sys_mret      = ctrl_i.sys_mret;
    assign ctrl_o.exc_valid     = ctrl_i.exc_valid;
    assign ctrl_o.exc_cause     = ctrl_i.exc_cause;

endmodule
