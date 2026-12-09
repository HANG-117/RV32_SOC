module if_id_reg
    import cpu_if_pkg::*;
(
    input  logic        clk,
    input  logic        rst,
    input  logic        stall_i,
    input  logic        consume_i,
    input  logic        flush_i,

    input  if_id_data_t if_data_i,
    input  logic        if_pred_taken_i,
    input  logic        fetch_valid_i,
    input  logic        fetch_pending_i,
    output logic        fetch_request_ready_o,
    output logic        if_id_valid_o,
    output if_id_data_t if_id_data_o,
    output logic        if_pred_taken_o
);

    if_id_data_t slot_data_q [0:3];
    logic        slot_pred_q [0:3];
    logic [1:0]  head_q;
    logic [1:0]  tail_q;
    logic [2:0]  count_q;
    logic        fetch_accept;
    logic        payload_write;
    logic        push;
    logic        pop;
    logic        head_valid;
    logic        fetch_ready;
    logic [2:0]  count_after_enqueue;

    function automatic logic [1:0] next_slot(input logic [1:0] slot);
        next_slot = slot + 2'd1;
    endfunction

    assign head_valid    = (count_q != 3'd0);
    assign fetch_ready   = (count_q != 3'd4);
    assign fetch_accept  = fetch_valid_i && !stall_i && !flush_i;
    assign payload_write = fetch_valid_i && !stall_i && fetch_ready;
    assign push          = fetch_accept && fetch_ready;
    assign pop           = consume_i && head_valid;

    always_comb begin
        count_after_enqueue = count_q;
        if (push)
            count_after_enqueue = count_q + 3'd1;
    end

    assign fetch_request_ready_o = ({1'b0, count_after_enqueue} +
                                    {3'b000, fetch_pending_i} < 4'd4);
    assign if_id_valid_o   = head_valid;
    assign if_id_data_o    = slot_data_q[head_q];
    assign if_pred_taken_o = slot_pred_q[head_q];

    always_ff @(posedge clk) begin
        if (payload_write) begin
            slot_data_q[tail_q] <= if_data_i;
            slot_pred_q[tail_q] <= if_pred_taken_i;
        end
    end

    always_ff @(posedge clk) begin
        if (rst || flush_i) begin
            head_q  <= 2'd0;
            tail_q  <= 2'd0;
            count_q <= 3'd0;
        end else begin
            unique case ({push, pop})
                2'b10: begin
                    tail_q  <= next_slot(tail_q);
                    count_q <= count_q + 3'd1;
                end
                2'b01: begin
                    head_q  <= next_slot(head_q);
                    count_q <= count_q - 3'd1;
                end
                2'b11: begin
                    head_q <= next_slot(head_q);
                    tail_q <= next_slot(tail_q);
                end
                default: ;
            endcase
        end
    end

endmodule
