module mul (
    input  logic        clk,
    input  logic        rst,
    input  logic        cancel_i,
    input  logic        valid_i,
    input  logic        ready_i,
    input  logic [31:0] rs1_val_i,
    input  logic [31:0] rs2_val_i,
    input  logic        rs1_signed_i,
    input  logic        rs2_signed_i,
    input  logic        sel_high_i,
    output logic        valid_o,
    output logic [31:0] result_o
);

    typedef enum logic [1:0] {
        S_IDLE  = 2'd0,
        S_CALC1 = 2'd1,
        S_CALC2 = 2'd2
    } state_e;

    state_e           state;
    wire signed [32:0] a_ext = {(rs1_signed_i & rs1_val_i[31]), rs1_val_i};
    wire signed [32:0] b_ext = {(rs2_signed_i & rs2_val_i[31]), rs2_val_i};

    logic signed [32:0] a_reg;
    logic signed [32:0] b_reg;
    logic               sel_high_q;
    logic signed [65:0] mult_res_q;

    /* verilator lint_off UNUSEDSIGNAL */
    wire [1:0] mult_hi_unused = mult_res_q[65:64];
    /* verilator lint_on UNUSEDSIGNAL */

    assign valid_o  = (state == S_CALC2);
    assign result_o = sel_high_q ? mult_res_q[63:32] : mult_res_q[31:0];

    always_ff @(posedge clk) begin
        if (rst || cancel_i) begin
            state      <= S_IDLE;
            a_reg      <= 33'sd0;
            b_reg      <= 33'sd0;
            sel_high_q <= 1'b0;
            mult_res_q <= 66'sd0;
        end else begin
            mult_res_q <= a_reg * b_reg;

            unique case (state)
                S_IDLE: begin
                    if (valid_i) begin
                        a_reg      <= a_ext;
                        b_reg      <= b_ext;
                        sel_high_q <= sel_high_i;
                        state      <= S_CALC1;
                    end
                end
                S_CALC1: state <= S_CALC2;
                S_CALC2: if (ready_i) state <= S_IDLE;
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
