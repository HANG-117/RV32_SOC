`include "core_defs.svh"

module decoder (
    input  logic [31:0] opcode_i,
    output logic        load_o,
    output logic        store_o,
    output logic        branch_o,
    output logic        rd_valid_o,
    output logic        jump_o,
    output logic        jump_base_rs1_o,
    output logic        mul_o,
    output logic        mul_rs1_sign_o,
    output logic        mul_rs2_sign_o,
    output logic        mul_sel_hign_o,
    output logic        div_o,
    output logic        div_signed_o,
    output logic        div_rem_o,
    output logic [1:0]  mem_size_o,
    output logic        mem_unsigned_o,
    output logic [3:0]  alu_op_o,
    output logic        alu_rs1_sel_o,
    output logic        alu_rs2_sel_o,
    output logic        uses_rs1_o,
    output logic        uses_rs2_o,
    output logic        csr_o,
    output logic [2:0]  csr_op_o,
    output logic        sys_ecall_o,
    output logic        sys_ebreak_o,
    output logic        sys_mret_o,
    output logic        illegal_instr_o
);

    import cpu_csr_pkg::*;

    wire [6:0] opcode       = opcode_i[6:0];
    wire [2:0] funct3       = opcode_i[14:12];
    wire       funct7_bit30 = opcode_i[30];

    wire is_system    = (opcode == 7'b1110011);
    wire is_csr_instr = is_system && (funct3 != 3'b000);

    assign csr_o    = is_csr_instr;
    assign csr_op_o = is_csr_instr ? funct3 : CSR_OP_NONE;

    assign sys_ecall_o  = (opcode_i == 32'h0000_0073);
    assign sys_ebreak_o = (opcode_i == 32'h0010_0073);
    assign sys_mret_o   = (opcode_i == 32'h3020_0073);
    wire   sys_wfi      = (opcode_i == 32'h1050_0073);

    wire is_fence = (opcode == 7'b0001111) &&
                    (funct3 == 3'b000) &&
                    (opcode_i[11:7]  == 5'b00000) &&
                    (opcode_i[19:15] == 5'b00000);
    wire is_fence_i = (opcode_i == 32'h0000_100f);

    wire is_r_type_alu = (opcode == 7'b0110011);
    wire is_i_type_alu = (opcode == 7'b0010011);

    always_comb begin
        logic uses_rs1, uses_rs2;
        uses_rs1 = 1'b0;
        uses_rs2 = 1'b0;

        if (is_r_type_alu) begin
            uses_rs1 = 1'b1;
            uses_rs2 = 1'b1;
        end else begin
            unique0 case (opcode)
                7'b0010011,
                7'b0000011,
                7'b1100111:
                    uses_rs1 = 1'b1;
                7'b0100011,
                7'b1100011: begin
                    uses_rs1 = 1'b1;
                    uses_rs2 = 1'b1;
                end
                default: ;
            endcase

            if (is_csr_instr && !funct3[2])
                uses_rs1 = 1'b1;
        end

        uses_rs1_o = uses_rs1;
        uses_rs2_o = uses_rs2;
    end

    logic use_alt;
    always_comb begin
        use_alt = 1'b0;
        if (is_r_type_alu && (funct3 == 3'b000))
            use_alt = funct7_bit30;
        else if ((is_i_type_alu || is_r_type_alu) && (funct3 == 3'b101))
            use_alt = funct7_bit30;
    end

    always_comb begin
        alu_rs1_sel_o = 1'b0;
        alu_rs2_sel_o = 1'b0;
        unique case (opcode)
            7'b0010011,
            7'b0000011,
            7'b1100111,
            7'b0100011,
            7'b0110111: begin
                alu_rs1_sel_o = 1'b0;
                alu_rs2_sel_o = 1'b1;
            end
            7'b1101111,
            7'b0010111: begin
                alu_rs1_sel_o = 1'b1;
                alu_rs2_sel_o = 1'b1;
            end
            default: ;
        endcase
    end

    always_comb begin
        if (opcode == 7'b0110111)
            alu_op_o = `ALU_LUI;
        else if (is_r_type_alu || is_i_type_alu)
            alu_op_o = {use_alt, funct3};
        else if (opcode == 7'b1100011)
            alu_op_o = `ALU_SUB;
        else
            alu_op_o = `ALU_ADD;
    end

    wire is_lsu = (opcode == 7'b0000011) || (opcode == 7'b0100011);
    assign mem_size_o     = is_lsu ? funct3[1:0] : `MEM_SIZE_WORD;
    assign mem_unsigned_o = (opcode == 7'b0000011) && funct3[2];

    wire is_jalr  = ((opcode_i & `INST_JALR_MASK) == `INST_JALR);
    wire is_jal   = ((opcode_i & `INST_JAL_MASK)  == `INST_JAL);
    wire is_lui   = ((opcode_i & `INST_LUI_MASK)  == `INST_LUI);
    wire is_auipc = ((opcode_i & `INST_AUIPC_MASK)== `INST_AUIPC);

    wire is_addi  = ((opcode_i & `INST_ADDI_MASK) == `INST_ADDI);
    wire is_slli  = ((opcode_i & `INST_SLLI_MASK) == `INST_SLLI);
    wire is_slti  = ((opcode_i & `INST_SLTI_MASK) == `INST_SLTI);
    wire is_sltiu = ((opcode_i & `INST_SLTIU_MASK)== `INST_SLTIU);
    wire is_xori  = ((opcode_i & `INST_XORI_MASK) == `INST_XORI);
    wire is_srli  = ((opcode_i & `INST_SRLI_MASK) == `INST_SRLI);
    wire is_srai  = ((opcode_i & `INST_SRAI_MASK) == `INST_SRAI);
    wire is_ori   = ((opcode_i & `INST_ORI_MASK)  == `INST_ORI);
    wire is_andi  = ((opcode_i & `INST_ANDI_MASK) == `INST_ANDI);

    wire is_add   = ((opcode_i & `INST_ADD_MASK)  == `INST_ADD);
    wire is_sub   = ((opcode_i & `INST_SUB_MASK)  == `INST_SUB);
    wire is_sll   = ((opcode_i & `INST_SLL_MASK)  == `INST_SLL);
    wire is_slt   = ((opcode_i & `INST_SLT_MASK)  == `INST_SLT);
    wire is_sltu  = ((opcode_i & `INST_SLTU_MASK) == `INST_SLTU);
    wire is_xor   = ((opcode_i & `INST_XOR_MASK)  == `INST_XOR);
    wire is_srl   = ((opcode_i & `INST_SRL_MASK)  == `INST_SRL);
    wire is_sra   = ((opcode_i & `INST_SRA_MASK)  == `INST_SRA);
    wire is_or    = ((opcode_i & `INST_OR_MASK)   == `INST_OR);
    wire is_and   = ((opcode_i & `INST_AND_MASK)  == `INST_AND);

    wire is_lb    = ((opcode_i & `INST_LB_MASK)   == `INST_LB);
    wire is_lh    = ((opcode_i & `INST_LH_MASK)   == `INST_LH);
    wire is_lw    = ((opcode_i & `INST_LW_MASK)   == `INST_LW);
    wire is_lbu   = ((opcode_i & `INST_LBU_MASK)  == `INST_LBU);
    wire is_lhu   = ((opcode_i & `INST_LHU_MASK)  == `INST_LHU);

    wire is_sb    = ((opcode_i & `INST_SB_MASK)   == `INST_SB);
    wire is_sh    = ((opcode_i & `INST_SH_MASK)   == `INST_SH);
    wire is_sw    = ((opcode_i & `INST_SW_MASK)   == `INST_SW);

    wire is_beq   = ((opcode_i & `INST_BEQ_MASK)  == `INST_BEQ);
    wire is_bne   = ((opcode_i & `INST_BNE_MASK)  == `INST_BNE);
    wire is_blt   = ((opcode_i & `INST_BLT_MASK)  == `INST_BLT);
    wire is_bge   = ((opcode_i & `INST_BGE_MASK)  == `INST_BGE);
    wire is_bltu  = ((opcode_i & `INST_BLTU_MASK) == `INST_BLTU);
    wire is_bgeu  = ((opcode_i & `INST_BGEU_MASK) == `INST_BGEU);

    wire is_mul    = ((opcode_i & `INST_MUL_MASK)    == `INST_MUL);
    wire is_mulh   = ((opcode_i & `INST_MULH_MASK)   == `INST_MULH);
    wire is_mulhsu = ((opcode_i & `INST_MULHSU_MASK) == `INST_MULHSU);
    wire is_mulhu  = ((opcode_i & `INST_MULHU_MASK)  == `INST_MULHU);
    wire is_div    = ((opcode_i & `INST_DIV_MASK)    == `INST_DIV);
    wire is_divu   = ((opcode_i & `INST_DIVU_MASK)   == `INST_DIVU);
    wire is_rem    = ((opcode_i & `INST_REM_MASK)    == `INST_REM);
    wire is_remu   = ((opcode_i & `INST_REMU_MASK)   == `INST_REMU);

    assign rd_valid_o = is_jalr  || is_jal   || is_lui   || is_auipc ||
                        is_addi  || is_slli  || is_slti  || is_sltiu ||
                        is_xori  || is_srli  || is_srai  || is_ori   || is_andi ||
                        is_add   || is_sub   || is_sll   || is_slt   || is_sltu ||
                        is_xor   || is_srl   || is_sra   || is_or    || is_and  ||
                        is_lb    || is_lh    || is_lw    || is_lbu   || is_lhu  ||
                        is_mul   || is_mulh  || is_mulhsu|| is_mulhu ||
                        is_div   || is_divu  || is_rem   || is_remu  ||
                        is_csr_instr;

    assign load_o          = is_lb || is_lh || is_lw || is_lbu || is_lhu;
    assign store_o         = is_sb || is_sh || is_sw;
    assign branch_o        = is_beq || is_bne || is_blt || is_bge || is_bltu || is_bgeu;
    assign jump_o          = is_jal || is_jalr;
    assign jump_base_rs1_o = is_jalr;

    assign mul_o          = is_mul || is_mulh || is_mulhsu || is_mulhu;
    assign mul_rs1_sign_o = is_mulh || is_mulhsu;
    assign mul_rs2_sign_o = is_mulh;
    assign mul_sel_hign_o = is_mulh || is_mulhsu || is_mulhu;

    assign div_o        = is_div || is_divu || is_rem || is_remu;
    assign div_signed_o = is_div || is_rem;
    assign div_rem_o    = is_rem || is_remu;

    wire legal_instr = rd_valid_o ||
                       store_o ||
                       branch_o ||
                       is_fence ||
                       is_fence_i ||
                       sys_ecall_o ||
                       sys_ebreak_o ||
                       sys_mret_o ||
                       sys_wfi;

    assign illegal_instr_o = !legal_instr;

endmodule
