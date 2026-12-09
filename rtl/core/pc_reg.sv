module pc_reg #(
    parameter logic [31:0] RESET_PC = 32'h8000_0000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        stall_i,

    input  logic        redirect_valid_i,
    input  logic [31:0] redirect_target_i,

    input  logic        if_pred_taken_i,
    input  logic [31:0] if_pred_target_i,

    output logic [31:0] pc_curr_o
);

    always_ff @(posedge clk) begin
        if (rst) begin
            pc_curr_o <= RESET_PC;
        end else if (redirect_valid_i) begin
            pc_curr_o <= redirect_target_i;
        end else if (!stall_i) begin
            pc_curr_o <= if_pred_taken_i ? if_pred_target_i : (pc_curr_o + 32'd4);
        end
    end

endmodule
