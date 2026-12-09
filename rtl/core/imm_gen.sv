module imm_gen (
    input  logic [31:0] instr_i,
    output logic [31:0] imm_o
);

    /* verilator lint_off UNUSEDSIGNAL */
    wire [6:0] instr_low_unused = instr_i[6:0];
    /* verilator lint_on UNUSEDSIGNAL */

    always_comb begin
        unique case (instr_i[6:0])
            7'b0010011,
            7'b0000011,
            7'b1100111: imm_o = {{20{instr_i[31]}}, instr_i[31:20]};
            7'b0100011: imm_o = {{20{instr_i[31]}}, instr_i[31:25], instr_i[11:7]};
            7'b1100011: imm_o = {{20{instr_i[31]}}, instr_i[7], instr_i[30:25], instr_i[11:8], 1'b0};
            7'b0110111,
            7'b0010111: imm_o = {instr_i[31:12], 12'b0};
            7'b1101111: imm_o = {{12{instr_i[31]}}, instr_i[19:12], instr_i[20], instr_i[30:21], 1'b0};
            default:    imm_o = 32'h0000_0000;
        endcase
    end

endmodule
