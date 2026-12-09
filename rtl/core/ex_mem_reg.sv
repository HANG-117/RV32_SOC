module ex_mem_reg
    import cpu_ex_pkg::*;
(
    input  logic         clk,
    input  logic         rst,
    input  logic         mem_allowin_i,
    input  logic         redirect_i,
    input  logic         trap_flush_i,

    input  logic         valid_i,
    output logic         valid_o,

    input  ex_mem_data_t data_i,
    input  ex_mem_ctrl_t ctrl_i,

    output ex_mem_data_t data_o,
    output ex_mem_ctrl_t ctrl_o
);

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_o <= 1'b0;
        end else begin
            if (mem_allowin_i) begin
                data_o <= data_i;
                ctrl_o <= ctrl_i;
            end

            if (redirect_i || trap_flush_i)
                valid_o <= 1'b0;
            else if (mem_allowin_i)
                valid_o <= valid_i;
        end
    end

endmodule
