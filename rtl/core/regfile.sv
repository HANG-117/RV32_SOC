// 32x32 通用寄存器堆：2 组合读口 + 1 同步写口，x0 恒为 0
module regfile (
    input  logic        clk,
    input  logic        reg_rd_wen,
    input  logic [4:0]  reg_rd_addr,
    input  logic [4:0]  reg_rs1_addr,
    input  logic [4:0]  reg_rs2_addr,
    input  logic [31:0] reg_rd_wdata,
    output logic [31:0] reg_rs1_rdata,
    output logic [31:0] reg_rs2_rdata
);

    logic [31:0] rf [0:31];

    always_ff @(posedge clk) begin
        if (reg_rd_wen && (reg_rd_addr != 5'b0))
            rf[reg_rd_addr] <= reg_rd_wdata;
    end

    assign reg_rs1_rdata = (reg_rs1_addr == 5'b0) ? 32'b0 : rf[reg_rs1_addr];
    assign reg_rs2_rdata = (reg_rs2_addr == 5'b0) ? 32'b0 : rf[reg_rs2_addr];

endmodule
