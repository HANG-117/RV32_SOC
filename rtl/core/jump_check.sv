module jump_check (
    input  logic        valid_i,
    input  logic [31:0] rs1_val_i,
    input  logic [31:0] rs2_val_i,
    input  logic [31:0] imm_i,
    input  logic [31:0] branch_target_i,
    input  logic [31:0] pred_target_i,
    input  logic [31:0] pc_plus4_i,
    input  logic        branch_i,
    input  logic        jump_i,
    input  logic        jump_base_rs1_i,
    input  logic [2:0]  br_type_i,
    input  logic        pred_taken_i,

    output logic        mispredict,
    output logic [31:0] recovery_pc,
    output logic        actual_taken,
    output logic [31:0] actual_target
);

    logic condition_met;

    always_comb begin
        unique case (br_type_i)
            3'b000: condition_met = (rs1_val_i == rs2_val_i);
            3'b001: condition_met = (rs1_val_i != rs2_val_i);
            3'b100: condition_met = ($signed(rs1_val_i) <  $signed(rs2_val_i));
            3'b101: condition_met = ($signed(rs1_val_i) >= $signed(rs2_val_i));
            3'b110: condition_met = (rs1_val_i <  rs2_val_i);
            3'b111: condition_met = (rs1_val_i >= rs2_val_i);
            default: condition_met = 1'b0;
        endcase
    end

    assign actual_taken = valid_i && ((branch_i && condition_met) || jump_i);

    assign actual_target = (jump_i && jump_base_rs1_i)
                         ? ((rs1_val_i + imm_i) & 32'hffff_fffe)
                         : branch_target_i;

    wire target_is_matched = (actual_target == pred_target_i);

    assign mispredict = valid_i &&
                        (branch_i || jump_i) &&
                        ((actual_taken != pred_taken_i) ||
                         (actual_taken && !target_is_matched));

    assign recovery_pc = actual_taken ? actual_target : pc_plus4_i;

endmodule
