package cpu_csr_pkg;

    // Supervisor / PMP / compatibility CSR stubs
    localparam logic [11:0] CSR_SATP       = 12'h180;

    localparam logic [11:0] CSR_PMPCFG0    = 12'h3A0;
    localparam logic [11:0] CSR_PMPCFG1    = 12'h3A1;
    localparam logic [11:0] CSR_PMPCFG2    = 12'h3A2;
    localparam logic [11:0] CSR_PMPCFG3    = 12'h3A3;

    localparam logic [11:0] CSR_PMPADDR0   = 12'h3B0;
    localparam logic [11:0] CSR_PMPADDR1   = 12'h3B1;
    localparam logic [11:0] CSR_PMPADDR2   = 12'h3B2;
    localparam logic [11:0] CSR_PMPADDR3   = 12'h3B3;
    localparam logic [11:0] CSR_PMPADDR4   = 12'h3B4;
    localparam logic [11:0] CSR_PMPADDR5   = 12'h3B5;
    localparam logic [11:0] CSR_PMPADDR6   = 12'h3B6;
    localparam logic [11:0] CSR_PMPADDR7   = 12'h3B7;
    localparam logic [11:0] CSR_PMPADDR8   = 12'h3B8;
    localparam logic [11:0] CSR_PMPADDR9   = 12'h3B9;
    localparam logic [11:0] CSR_PMPADDR10  = 12'h3BA;
    localparam logic [11:0] CSR_PMPADDR11  = 12'h3BB;
    localparam logic [11:0] CSR_PMPADDR12  = 12'h3BC;
    localparam logic [11:0] CSR_PMPADDR13  = 12'h3BD;
    localparam logic [11:0] CSR_PMPADDR14  = 12'h3BE;
    localparam logic [11:0] CSR_PMPADDR15  = 12'h3BF;

    localparam logic [11:0] CSR_MNSTATUS   = 12'h744;

    // Machine information CSR
    localparam logic [11:0] CSR_MVENDORID  = 12'hF11;
    localparam logic [11:0] CSR_MARCHID    = 12'hF12;
    localparam logic [11:0] CSR_MIMPID     = 12'hF13;
    localparam logic [11:0] CSR_MHARTID    = 12'hF14;

    // CSR 指令 funct3 编码
    localparam logic [2:0] CSR_OP_NONE     = 3'b000;
    localparam logic [2:0] CSR_OP_RW       = 3'b001;
    localparam logic [2:0] CSR_OP_RS       = 3'b010;
    localparam logic [2:0] CSR_OP_RC       = 3'b011;
    localparam logic [2:0] CSR_OP_RWI      = 3'b101;
    localparam logic [2:0] CSR_OP_RSI      = 3'b110;
    localparam logic [2:0] CSR_OP_RCI      = 3'b111;

    // Machine CSR 地址
    localparam logic [11:0] CSR_MSTATUS    = 12'h300;
    localparam logic [11:0] CSR_MISA       = 12'h301;
    localparam logic [11:0] CSR_MEDELEG    = 12'h302;
    localparam logic [11:0] CSR_MIDELEG    = 12'h303;
    localparam logic [11:0] CSR_MIE        = 12'h304;
    localparam logic [11:0] CSR_MTVEC      = 12'h305;
    localparam logic [11:0] CSR_MCOUNTEREN = 12'h306;

    localparam logic [11:0] CSR_MSCRATCH   = 12'h340;
    localparam logic [11:0] CSR_MEPC       = 12'h341;
    localparam logic [11:0] CSR_MCAUSE     = 12'h342;
    localparam logic [11:0] CSR_MTVAL      = 12'h343;
    localparam logic [11:0] CSR_MIP        = 12'h344;

    localparam logic [11:0] CSR_MCYCLE     = 12'hB00;
    localparam logic [11:0] CSR_MINSTRET   = 12'hB02;
    localparam logic [11:0] CSR_MCYCLEH    = 12'hB80;
    localparam logic [11:0] CSR_MINSTRETH  = 12'hB82;

    // Unprivileged read-only counters
    localparam logic [11:0] CSR_CYCLE      = 12'hC00;
    localparam logic [11:0] CSR_TIME       = 12'hC01;
    localparam logic [11:0] CSR_INSTRET    = 12'hC02;
    localparam logic [11:0] CSR_CYCLEH     = 12'hC80;
    localparam logic [11:0] CSR_TIMEH      = 12'hC81;
    localparam logic [11:0] CSR_INSTRETH   = 12'hC82;

    // mstatus 位定义
    localparam int MSTATUS_MIE   = 3;
    localparam int MSTATUS_MPIE  = 7;
    localparam int MSTATUS_MPP_L = 11;
    localparam int MSTATUS_MPP_H = 12;

    // mip/mie 位定义
    localparam int IRQ_MSIP = 3;
    localparam int IRQ_MTIP = 7;
    localparam int IRQ_MEIP = 11;

    // Exception cause
    localparam logic [31:0] CAUSE_FETCH_ACCESS = 32'd1;
    localparam logic [31:0] CAUSE_ILLEGAL_INSN = 32'd2;
    localparam logic [31:0] CAUSE_BREAKPOINT   = 32'd3;
    localparam logic [31:0] CAUSE_LOAD_ACCESS  = 32'd5;
    localparam logic [31:0] CAUSE_STORE_ACCESS = 32'd7;
    localparam logic [31:0] CAUSE_ECALL_U      = 32'd8;
    localparam logic [31:0] CAUSE_ECALL_M      = 32'd11;

    // Interrupt cause
    localparam logic [31:0] CAUSE_MSI = 32'd3;
    localparam logic [31:0] CAUSE_MTI = 32'd7;
    localparam logic [31:0] CAUSE_MEI = 32'd11;

    localparam logic [1:0] PRIV_U = 2'b00;
    localparam logic [1:0] PRIV_M = 2'b11;

endpackage
