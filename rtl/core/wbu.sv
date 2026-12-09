module wbu (
    input  logic [4:0]  wb_rd_i,
    input  logic        wb_rd_valid_i,
    input  logic [31:0] wb_value_i,
    input  logic        mem_wb_valid_i,
    output logic [4:0]  reg_rd_addr_o,
    output logic        reg_rd_wen_o,
    output logic [31:0] reg_rd_wdata_o
);

    assign reg_rd_addr_o  = wb_rd_i;
    assign reg_rd_wen_o   = wb_rd_valid_i && mem_wb_valid_i;
    assign reg_rd_wdata_o = wb_value_i;

endmodule
