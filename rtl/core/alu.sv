`include "core_defs.svh"

module alu (
    input  logic [3:0]  alu_op,
    input  logic [31:0] alu_a,
    input  logic [31:0] alu_b,
    output logic [31:0] addsub_result,
    output logic [31:0] compare_result,
    output logic [31:0] logic_result,
    output logic [31:0] shift_result
);

    always_comb begin
        addsub_result = alu_a + (alu_b ^ {32{alu_op[3]}}) + {31'd0, alu_op[3]};
    end

    always_comb begin
        unique case (alu_op)
            `ALU_SLT:  compare_result = ($signed(alu_a) < $signed(alu_b)) ? 32'd1 : 32'd0;
            `ALU_SLTU: compare_result = (alu_a < alu_b) ? 32'd1 : 32'd0;
            default:   compare_result = 32'd0;
        endcase
    end

    always_comb begin
        unique case (alu_op)
            `ALU_AND: logic_result = alu_a & alu_b;
            `ALU_OR:  logic_result = alu_a | alu_b;
            `ALU_XOR: logic_result = alu_a ^ alu_b;
            default:  logic_result = 32'd0;
        endcase
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] alu_b_unused = alu_b;
    /* verilator lint_on UNUSEDSIGNAL */

    always_comb begin
        unique case (alu_op)
            `ALU_SLL: shift_result = alu_a << alu_b[4:0];
            `ALU_SRL: shift_result = alu_a >> alu_b[4:0];
            `ALU_SRA: shift_result = $signed(alu_a) >>> alu_b[4:0];
            default:  shift_result = 32'd0;
        endcase
    end

endmodule
