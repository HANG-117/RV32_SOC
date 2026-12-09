module div (
    input  logic        clk,
    input  logic        rst,
    input  logic        cancel_i,
    input  logic        valid_i,
    input  logic        ready_i,
    input  logic [31:0] dividend_i,
    input  logic [31:0] divisor_i,
    input  logic        is_signed_i,
    input  logic        is_rem_i,
    output logic        valid_o,
    output logic [31:0] result_o
);

    wire signed [31:0] dividend_signed = $signed(dividend_i);
    wire signed [31:0] divisor_signed  = $signed(divisor_i);

    wire dividend_neg = is_signed_i && dividend_signed[31];
    wire divisor_neg  = is_signed_i && divisor_signed[31];

    wire [31:0] dividend_abs = dividend_neg ? 32'(-dividend_signed) : dividend_i;
    wire [31:0] divisor_abs  = divisor_neg  ? 32'(-divisor_signed)  : divisor_i;

    wire result_neg = is_rem_i ? dividend_neg : (dividend_neg ^ divisor_neg);

    function automatic logic [5:0] get_lzc(input logic [31:0] val);
        logic [5:0] lzc = 6'd32;
        for (int i = 0; i < 32; i++) begin
            if (val[i]) lzc = 6'(31 - i);
        end
        return lzc;
    endfunction

    typedef enum logic [1:0] {
        IDLE = 2'b00,
        PREP = 2'b01,
        CALC = 2'b10,
        DONE = 2'b11
    } div_state_t;

    div_state_t  state;
    logic [4:0]  iter_cnt;
    logic [63:0] acc;
    logic [31:0] dividend_abs_r;
    logic [31:0] divisor_r;
    logic        is_rem_r;
    logic        result_neg_r;

    wire [63:0] acc_shift = {acc[62:0], 1'b0};
    wire [31:0] trial_rem = acc_shift[63:32];

    always_ff @(posedge clk) begin
        if (rst || cancel_i) begin
            state          <= IDLE;
            iter_cnt       <= 5'h0;
            acc            <= 64'h0;
            dividend_abs_r <= 32'h0;
            divisor_r      <= 32'h0;
            is_rem_r       <= 1'b0;
            result_neg_r   <= 1'b0;
        end else begin
            unique case (state)
                IDLE: begin
                    if (valid_i) begin
                        dividend_abs_r <= dividend_abs;
                        divisor_r      <= divisor_abs;
                        is_rem_r       <= is_rem_i;
                        result_neg_r   <= result_neg;
                        state          <= PREP;
                    end
                end

                PREP: begin
                    if (divisor_r == 32'h0) begin
                        acc   <= {dividend_abs_r, 32'hFFFF_FFFF};
                        state <= DONE;
                    end else if (dividend_abs_r < divisor_r) begin
                        acc   <= {dividend_abs_r, 32'h0};
                        state <= DONE;
                    end else if (dividend_abs_r == divisor_r) begin
                        acc   <= {32'h0, 32'h1};
                        state <= DONE;
                    end else begin
                        automatic logic [5:0] lzc = get_lzc(dividend_abs_r);
                        acc      <= {32'h0, dividend_abs_r} << lzc;
                        iter_cnt <= lzc[4:0];
                        state    <= CALC;
                    end
                end

                CALC: begin
                    if (trial_rem >= divisor_r)
                        acc <= {trial_rem - divisor_r, acc_shift[31:1], 1'b1};
                    else
                        acc <= acc_shift;

                    if (iter_cnt == 5'd31)
                        state <= DONE;
                    else
                        iter_cnt <= iter_cnt + 5'd1;
                end

                DONE: begin
                    if (ready_i)
                        state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

    assign valid_o = (state == DONE);

    wire [31:0] raw_result    = is_rem_r ? acc[63:32] : acc[31:0];
    wire [31:0] signed_result = result_neg_r ? (-raw_result) : raw_result;
    assign result_o = (!is_rem_r && divisor_r == 32'h0) ? 32'hFFFF_FFFF : signed_result;

endmodule
