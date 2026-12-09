module ex1_ex2_reg
    import cpu_ex_pkg::*;
(
    input  logic          clk,
    input  logic          rst,
    input  logic          ex2_allowin_i,
    input  logic          redirect_i,
    input  logic          trap_flush_i,
    input  logic          valid_i,

    input  ex1_ex2_data_t data_i,
    input  ex1_ex2_ctrl_t ctrl_i,

    output logic          valid_o,
    output ex1_ex2_data_t data_o,
    output ex1_ex2_ctrl_t ctrl_o
);

    always_ff @(posedge clk) begin
        if (rst) begin
            valid_o <= 1'b0;
        end else begin
            if (redirect_i || trap_flush_i)
                valid_o <= 1'b0;
            else if (ex2_allowin_i)
                valid_o <= valid_i;

            if (ex2_allowin_i) begin
                data_o <= data_i;
                ctrl_o <= ctrl_i;
            end
        end
    end

endmodule
