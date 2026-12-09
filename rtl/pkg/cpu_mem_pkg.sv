package cpu_mem_pkg;

    typedef struct packed {
        logic [31:0] pc;
        logic [31:0] instr;
        logic [4:0]  rd;
        logic [31:0] wb_value;
        logic [31:0] next_pc;
        logic [11:0] csr_addr;
        logic [31:0] csr_wdata;
    } mem_wb_data_t;

    typedef struct packed {
        logic        rd_valid;
        logic        csr;
        logic        csr_write;
        logic        sys_mret;
        logic        exc_valid;
        logic [31:0] exc_cause;
        logic [31:0] exc_tval;
    } mem_wb_ctrl_t;

endpackage
