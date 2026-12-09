package cpu_if_pkg;

    typedef struct packed {
        logic [31:0] pc;
        logic [31:0] instr;
        logic        fetch_err;
        logic [31:0] pred_target;
        logic [1:0]  local_pht_state;
        logic [1:0]  global_pht_state;
        logic [1:0]  chooser_state;
        logic [7:0]  local_pht_idx;
        logic [7:0]  global_pht_idx;
        logic [7:0]  chooser_idx;
    } if_id_data_t;

endpackage
