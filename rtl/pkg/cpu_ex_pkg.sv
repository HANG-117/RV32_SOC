package cpu_ex_pkg;

    // EX2 -> EX1 零气泡旁路通道分类
    typedef enum logic [2:0] {
        FWD_KIND_NONE    = 3'b000,
        FWD_KIND_ADD_SUB = 3'b001,
        FWD_KIND_COMPARE = 3'b010,
        FWD_KIND_LOGIC   = 3'b011,
        FWD_KIND_SHIFT   = 3'b100,
        FWD_KIND_LUI     = 3'b101,
        FWD_KIND_PC4     = 3'b110
    } fwd_kind_t;

    function automatic fwd_kind_t fwd_kind_from_alu_op(
        input logic [3:0] alu_op
    );
        unique case (alu_op)
            4'b0000,
            4'b1000: fwd_kind_from_alu_op = FWD_KIND_ADD_SUB;
            4'b0010,
            4'b0011: fwd_kind_from_alu_op = FWD_KIND_COMPARE;
            4'b0111,
            4'b0110,
            4'b0100: fwd_kind_from_alu_op = FWD_KIND_LOGIC;
            4'b0001,
            4'b0101,
            4'b1101: fwd_kind_from_alu_op = FWD_KIND_SHIFT;
            4'b1110: fwd_kind_from_alu_op = FWD_KIND_LUI;
            default: fwd_kind_from_alu_op = FWD_KIND_NONE;
        endcase
    endfunction

    typedef struct packed {
        logic [31:0] pc;
        logic [31:0] instr;
        logic [4:0]  rd;
        logic [31:0] imm;
        logic [31:0] rs1_val;
        logic [31:0] rs2_val;
        logic [31:0] alu_a;
        logic [31:0] alu_b;
        logic [31:0] pc_plus4;
        logic [31:0] branch_target;
        logic [31:0] pred_target;
        logic [1:0]  local_pht_state;
        logic [1:0]  global_pht_state;
        logic [1:0]  chooser_state;
        logic [7:0]  local_pht_idx;
        logic [7:0]  global_pht_idx;
        logic [7:0]  chooser_idx;
        logic [11:0] csr_addr;
        logic [31:0] csr_rdata_shadow;
        logic        csr_illegal_shadow;
    } ex1_ex2_data_t;

    typedef struct packed {
        logic        load;
        logic        store;
        logic        branch;
        logic        rd_valid;
        logic        jump;
        logic        jump_base_rs1;
        logic        mem_unsigned;
        logic [1:0]  mem_size;
        logic [2:0]  br_type;
        logic [3:0]  alu_op;
        fwd_kind_t   fwd_kind;
        logic        pred_taken;
        logic        mul;
        logic        mul_rs1_sign;
        logic        mul_rs2_sign;
        logic        mul_sel_hign;
        logic        div;
        logic        div_signed;
        logic        div_rem;
        logic        csr;
        logic [2:0]  csr_op;
        logic        sys_mret;
        logic        exc_valid;
        logic [31:0] exc_cause;
    } ex1_ex2_ctrl_t;

    typedef struct packed {
        logic [31:0] pc;
        logic [31:0] instr;
        logic [4:0]  rd;
        logic [31:0] alu_result;
        logic [31:0] rs2_val;
        logic        bypass_valid;
        logic [31:0] bypass_value;
        logic [1:0]  addr_offset;
        logic [31:0] pc_plus4;
        logic        actual_taken;
        logic [31:0] actual_target;
        logic        mispredict;
        logic [31:0] recovery_pc;
        logic [1:0]  local_pht_state;
        logic [1:0]  global_pht_state;
        logic [1:0]  chooser_state;
        logic [7:0]  local_pht_idx;
        logic [7:0]  global_pht_idx;
        logic [7:0]  chooser_idx;
        logic [11:0] csr_addr;
        logic [31:0] csr_wdata;
    } ex_mem_data_t;

    typedef struct packed {
        logic        load;
        logic        store;
        logic        branch;
        logic        rd_valid;
        logic        jump;
        logic        mem_unsigned;
        logic [1:0]  mem_size;
        logic        csr;
        logic        csr_write;
        logic        sys_mret;
        logic        exc_valid;
        logic [31:0] exc_cause;
        logic [31:0] exc_tval;
    } ex_mem_ctrl_t;

endpackage
