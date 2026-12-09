module branch_predictor #(
    parameter int BTB_AW   = 6,
    parameter int PHT_AW   = 8,
    parameter int TAG_BITS = 10,
    parameter int GHR_BITS = 12
) (
    input  logic              clk,
    input  logic              rst,

    // IF 阶段 L0 组合预测
    input  logic [31:0]       if_pc_i,
    input  logic              if_req_fire_i,
    output logic              pred_taken_o,
    output logic [31:0]       pred_target_o,

    output logic [1:0]        if_local_pht_state_o,
    output logic [1:0]        if_global_pht_state_o,
    output logic [1:0]        if_chooser_state_o,
    output logic [PHT_AW-1:0] if_local_pht_idx_o,
    output logic [PHT_AW-1:0] if_global_pht_idx_o,
    output logic [PHT_AW-1:0] if_chooser_idx_o,

    // 下一拍寄存的 L1 修正预测
    output logic              l1_valid_o,
    output logic [31:0]       l1_pc_o,
    output logic              l1_pred_taken_o,
    output logic [31:0]       l1_pred_target_o,
    output logic [1:0]        l1_local_pht_state_o,
    output logic [1:0]        l1_global_pht_state_o,
    output logic [1:0]        l1_chooser_state_o,
    output logic [PHT_AW-1:0] l1_local_pht_idx_o,
    output logic [PHT_AW-1:0] l1_global_pht_idx_o,
    output logic [PHT_AW-1:0] l1_chooser_idx_o,

    // MEM 阶段训练更新
    input  logic [31:0]       mem_pc_i,
    input  logic              mem_is_branch_i,
    input  logic              mem_is_jump_i,
    input  logic              mem_actual_taken_i,
    input  logic [31:0]       mem_actual_target_i,

    input  logic [1:0]        mem_old_local_pht_state_i,
    input  logic [1:0]        mem_old_global_pht_state_i,
    input  logic [1:0]        mem_old_chooser_state_i,
    input  logic [PHT_AW-1:0] mem_old_local_pht_idx_i,
    input  logic [PHT_AW-1:0] mem_old_global_pht_idx_i,
    input  logic [PHT_AW-1:0] mem_old_chooser_idx_i
);

    localparam int BTB_DEPTH = 1 << BTB_AW;
    localparam int PHT_DEPTH = 1 << PHT_AW;

    localparam logic [1:0]
        NT_STRONG = 2'b00,
        NT_WEAK   = 2'b01,
        T_WEAK    = 2'b10,
        T_STRONG  = 2'b11;

    logic [31:0]       btb_target [0:BTB_DEPTH-1];
    logic [TAG_BITS-1:0] btb_tag  [0:BTB_DEPTH-1];
    logic              btb_valid  [0:BTB_DEPTH-1];
    logic              btb_is_jump[0:BTB_DEPTH-1];

    logic [1:0]        l0_pht     [0:BTB_DEPTH-1];
    logic [PHT_AW-1:0] local_hist [0:BTB_DEPTH-1];
    logic [1:0]        local_pht  [0:PHT_DEPTH-1];
    logic [1:0]        global_pht [0:PHT_DEPTH-1];
    logic [1:0]        chooser    [0:PHT_DEPTH-1];

    logic [GHR_BITS-1:0] global_history;
    logic [GHR_BITS-1:0] global_history_if_q;
    logic [GHR_BITS-1:0] global_history_next;

    function automatic logic [1:0] sat_update(
        input logic [1:0] state,
        input logic       taken
    );
        unique case (state)
            NT_STRONG: sat_update = taken ? NT_WEAK  : NT_STRONG;
            NT_WEAK:   sat_update = taken ? T_WEAK   : NT_STRONG;
            T_WEAK:    sat_update = taken ? T_STRONG : NT_WEAK;
            T_STRONG:  sat_update = taken ? T_STRONG : T_WEAK;
            default:   sat_update = T_WEAK;
        endcase
    endfunction

    function automatic logic [PHT_AW-1:0] fold_history(input logic [GHR_BITS-1:0] hist);
        logic [PHT_AW-1:0] folded;
        folded = '0;
        for (int i = 0; i < GHR_BITS; i++) begin
            folded[i % PHT_AW] = folded[i % PHT_AW] ^ hist[i];
        end
        fold_history = folded;
    endfunction

    function automatic logic choose_taken(
        input logic local_taken,
        input logic global_taken,
        input logic choose_global
    );
        choose_taken = (local_taken == global_taken) ? local_taken :
                       (choose_global ? global_taken : local_taken);
    endfunction

    wire [BTB_AW-1:0]   if_btb_idx = if_pc_i[BTB_AW+1:2];
    wire [TAG_BITS-1:0] if_tag     = if_pc_i[BTB_AW+TAG_BITS+1:BTB_AW+2];
    wire if_btb_hit = btb_valid[if_btb_idx] && (btb_tag[if_btb_idx] == if_tag);

    wire [1:0] if_l0_state = l0_pht[if_btb_idx];
    assign pred_taken_o  = if_btb_hit && (btb_is_jump[if_btb_idx] || if_l0_state[1]);
    assign pred_target_o = if_btb_hit ? btb_target[if_btb_idx] : 32'h0000_0000;

    wire [PHT_AW-1:0] if_local_hist  = local_hist[if_btb_idx];
    wire [PHT_AW-1:0] if_pc_hash     = if_pc_i[PHT_AW+1:2] ^ if_pc_i[(2*PHT_AW)+1:PHT_AW+2];
    wire [PHT_AW-1:0] if_global_fold = fold_history(global_history_if_q);
    wire [PHT_AW-1:0] if_local_idx   = if_pc_hash ^ if_local_hist;
    wire [PHT_AW-1:0] if_global_idx  = if_pc_hash ^ if_global_fold;
    wire [PHT_AW-1:0] if_chooser_idx = if_pc_hash ^ if_local_hist ^ if_global_fold;

    wire [1:0] if_local_state   = local_pht[if_local_idx];
    wire [1:0] if_global_state  = global_pht[if_global_idx];
    wire [1:0] if_chooser_state = chooser[if_chooser_idx];
    wire if_l1_dir_taken  = choose_taken(if_local_state[1], if_global_state[1], if_chooser_state[1]);
    wire if_l1_pred_taken = if_btb_hit && (btb_is_jump[if_btb_idx] || if_l1_dir_taken);

    assign if_local_pht_state_o  = if_l0_state;
    assign if_global_pht_state_o = if_l0_state;
    assign if_chooser_state_o    = T_WEAK;
    assign if_local_pht_idx_o    = {{(PHT_AW-BTB_AW){1'b0}}, if_btb_idx};
    assign if_global_pht_idx_o   = {{(PHT_AW-BTB_AW){1'b0}}, if_btb_idx};
    assign if_chooser_idx_o      = {{(PHT_AW-BTB_AW){1'b0}}, if_btb_idx};

    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] mem_pc_unused = mem_pc_i;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [BTB_AW-1:0]   mem_btb_idx = mem_pc_i[BTB_AW+1:2];
    wire [TAG_BITS-1:0] mem_tag     = mem_pc_i[BTB_AW+TAG_BITS+1:BTB_AW+2];

    wire mem_update_valid = mem_is_branch_i;
    wire mem_update_cond  = mem_update_valid && !mem_is_jump_i;
    wire [PHT_AW-1:0] mem_local_hist_next = {local_hist[mem_btb_idx][PHT_AW-2:0], mem_actual_taken_i};
    assign global_history_next =
        mem_update_cond ? {global_history[GHR_BITS-2:0], mem_actual_taken_i}
                        : global_history;

    wire mem_local_was_right  = (mem_old_local_pht_state_i[1]  == mem_actual_taken_i);
    wire mem_global_was_right = (mem_old_global_pht_state_i[1] == mem_actual_taken_i);

    always_ff @(posedge clk) begin
        if (rst) begin
            global_history      <= '0;
            global_history_if_q <= '0;
            l1_valid_o          <= 1'b0;
            for (int i = 0; i < BTB_DEPTH; i++) begin
                btb_valid[i]   <= 1'b0;
                btb_is_jump[i] <= 1'b0;
                btb_tag[i]     <= '0;
                btb_target[i]  <= '0;
                l0_pht[i]      <= T_WEAK;
                local_hist[i]  <= '0;
            end
            for (int i = 0; i < PHT_DEPTH; i++) begin
                local_pht[i]  <= T_WEAK;
                global_pht[i] <= T_WEAK;
                chooser[i]    <= T_WEAK;
            end
        end else begin
            global_history_if_q <= global_history_next;
            l1_valid_o          <= if_req_fire_i;

            l1_pc_o               <= if_pc_i;
            l1_pred_taken_o       <= if_l1_pred_taken;
            l1_pred_target_o      <= if_btb_hit ? btb_target[if_btb_idx] : 32'h0;
            l1_local_pht_state_o  <= if_local_state;
            l1_global_pht_state_o <= if_global_state;
            l1_chooser_state_o    <= if_chooser_state;
            l1_local_pht_idx_o    <= if_local_idx;
            l1_global_pht_idx_o   <= if_global_idx;
            l1_chooser_idx_o      <= if_chooser_idx;

            if (mem_update_valid) begin
                btb_valid[mem_btb_idx]   <= 1'b1;
                btb_is_jump[mem_btb_idx] <= mem_is_jump_i;
                btb_tag[mem_btb_idx]     <= mem_tag;
                btb_target[mem_btb_idx]  <= mem_actual_target_i;
                l0_pht[mem_btb_idx]      <= mem_is_jump_i
                                          ? T_STRONG
                                          : sat_update(l0_pht[mem_btb_idx], mem_actual_taken_i);

                if (mem_update_cond) begin
                    global_history <= global_history_next;
                    local_pht[mem_old_local_pht_idx_i] <=
                        sat_update(mem_old_local_pht_state_i, mem_actual_taken_i);
                    global_pht[mem_old_global_pht_idx_i] <=
                        sat_update(mem_old_global_pht_state_i, mem_actual_taken_i);
                    if (mem_local_was_right != mem_global_was_right) begin
                        chooser[mem_old_chooser_idx_i] <=
                            sat_update(mem_old_chooser_state_i, mem_global_was_right);
                    end
                    local_hist[mem_btb_idx] <= mem_local_hist_next;
                end
            end
        end
    end

endmodule
