module mem_wb_reg
    import cpu_mem_pkg::*;
(
    input  logic         clk,
    input  logic         rst,
    input  logic         trap_flush_i,

    input  logic         valid_i,
    output logic         valid_o,

    input  mem_wb_data_t data_i,
    input  mem_wb_ctrl_t ctrl_i,

    output mem_wb_data_t data_o,
    output mem_wb_ctrl_t ctrl_o
);

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_o <= 1'b0;
        end else begin
            data_o  <= data_i;
            ctrl_o  <= ctrl_i;
            valid_o <= trap_flush_i ? 1'b0 : valid_i;
        end
    end

endmodule
