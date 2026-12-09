module csr_file
    import cpu_csr_pkg::*;
(
    input  logic        clk,
    input  logic        rst,

    // EX1 阶段 CSR 读
    input  logic [11:0] csr_raddr_i,
    output logic [31:0] csr_rdata_o,
    output logic        csr_illegal_o,

    // WB/commit 阶段 CSR 写
    input  logic        csr_we_i,
    input  logic [11:0] csr_waddr_i,
    input  logic [31:0] csr_wdata_i,

    // Trap 进入与 mret
    input  logic        trap_enter_i,
    input  logic        trap_is_irq_i,
    input  logic [31:0] trap_pc_i,
    input  logic [31:0] trap_cause_i,
    input  logic [31:0] trap_tval_i,
    input  logic        mret_i,

    // 退休计数
    input  logic        commit_i,

    // 中断源与平台时间
    input  logic        msip_i,
    input  logic        mtip_i,
    input  logic        meip_i,
    input  logic [63:0] time_counter_i,

    output logic [31:0] mtvec_o,
    output logic [31:0] mepc_o,
    output logic        irq_pending_o,
    output logic [31:0] irq_cause_o,
    output logic [1:0]  current_priv_o
);

    /* verilator lint_off UNUSEDSIGNAL */
    wire [1:0] trap_pc_low_unused = trap_pc_i[1:0];
    /* verilator lint_on UNUSEDSIGNAL */

    logic [31:0] mstatus;
    logic [31:0] mie;
    logic [31:0] mtvec;
    logic [31:0] mscratch;
    logic [31:0] mepc;
    logic [31:0] mcause;
    logic [31:0] mtval;

    logic [63:0] mcycle;
    logic [63:0] minstret;

    logic [31:0] mip_comb;
    logic        msip_q;
    logic        mtip_q;
    logic        meip_q;

    // 兼容 CSR stubs（riscv-tests 启动代码会访问 PMP / satp / medeleg 等）
    logic [31:0] mnstatus;
    logic [31:0] pmpcfg0, pmpcfg1, pmpcfg2, pmpcfg3;
    logic [31:0] pmpaddr0,  pmpaddr1,  pmpaddr2,  pmpaddr3;
    logic [31:0] pmpaddr4,  pmpaddr5,  pmpaddr6,  pmpaddr7;
    logic [31:0] pmpaddr8,  pmpaddr9,  pmpaddr10, pmpaddr11;
    logic [31:0] pmpaddr12, pmpaddr13, pmpaddr14, pmpaddr15;
    logic [31:0] medeleg;
    logic [31:0] mideleg;
    logic [31:0] mcounteren;

    logic [1:0] current_priv;

    localparam logic [31:0] MISA_CONST = 32'h4000_1100; // RV32IM

    assign mtvec_o        = mtvec;
    assign mepc_o         = mepc;
    assign current_priv_o = current_priv;

    always_comb begin
        mip_comb           = 32'b0;
        mip_comb[IRQ_MSIP] = msip_q;
        mip_comb[IRQ_MTIP] = mtip_q;
        mip_comb[IRQ_MEIP] = meip_q;
    end

    always_comb begin
        csr_illegal_o = 1'b0;
        unique case (csr_raddr_i)
            CSR_MSTATUS:    csr_rdata_o = mstatus;
            CSR_MISA:       csr_rdata_o = MISA_CONST;
            CSR_MIE:        csr_rdata_o = mie;
            CSR_MTVEC:      csr_rdata_o = mtvec;
            CSR_MSCRATCH:   csr_rdata_o = mscratch;
            CSR_MEPC:       csr_rdata_o = mepc;
            CSR_MCAUSE:     csr_rdata_o = mcause;
            CSR_MTVAL:      csr_rdata_o = mtval;
            CSR_MIP:        csr_rdata_o = mip_comb;

            CSR_SATP:       csr_rdata_o = 32'b0;

            CSR_PMPCFG0:    csr_rdata_o = pmpcfg0;
            CSR_PMPCFG1:    csr_rdata_o = pmpcfg1;
            CSR_PMPCFG2:    csr_rdata_o = pmpcfg2;
            CSR_PMPCFG3:    csr_rdata_o = pmpcfg3;

            CSR_PMPADDR0:   csr_rdata_o = pmpaddr0;
            CSR_PMPADDR1:   csr_rdata_o = pmpaddr1;
            CSR_PMPADDR2:   csr_rdata_o = pmpaddr2;
            CSR_PMPADDR3:   csr_rdata_o = pmpaddr3;
            CSR_PMPADDR4:   csr_rdata_o = pmpaddr4;
            CSR_PMPADDR5:   csr_rdata_o = pmpaddr5;
            CSR_PMPADDR6:   csr_rdata_o = pmpaddr6;
            CSR_PMPADDR7:   csr_rdata_o = pmpaddr7;
            CSR_PMPADDR8:   csr_rdata_o = pmpaddr8;
            CSR_PMPADDR9:   csr_rdata_o = pmpaddr9;
            CSR_PMPADDR10:  csr_rdata_o = pmpaddr10;
            CSR_PMPADDR11:  csr_rdata_o = pmpaddr11;
            CSR_PMPADDR12:  csr_rdata_o = pmpaddr12;
            CSR_PMPADDR13:  csr_rdata_o = pmpaddr13;
            CSR_PMPADDR14:  csr_rdata_o = pmpaddr14;
            CSR_PMPADDR15:  csr_rdata_o = pmpaddr15;

            CSR_MEDELEG:    csr_rdata_o = medeleg;
            CSR_MIDELEG:    csr_rdata_o = mideleg;
            CSR_MCOUNTEREN: csr_rdata_o = mcounteren;
            CSR_MNSTATUS:   csr_rdata_o = mnstatus;

            CSR_MVENDORID,
            CSR_MARCHID,
            CSR_MIMPID,
            CSR_MHARTID:    csr_rdata_o = 32'b0;

            CSR_MCYCLE,
            CSR_CYCLE:      csr_rdata_o = mcycle[31:0];
            CSR_MCYCLEH,
            CSR_CYCLEH:     csr_rdata_o = mcycle[63:32];
            CSR_MINSTRET,
            CSR_INSTRET:    csr_rdata_o = minstret[31:0];
            CSR_MINSTRETH,
            CSR_INSTRETH:   csr_rdata_o = minstret[63:32];
            CSR_TIME:       csr_rdata_o = time_counter_i[31:0];
            CSR_TIMEH:      csr_rdata_o = time_counter_i[63:32];

            default: begin
                csr_rdata_o   = 32'b0;
                csr_illegal_o = 1'b1;
            end
        endcase
    end

    wire [31:0] enabled_irq = mie & mip_comb;

    always_comb begin
        irq_pending_o = 1'b0;
        irq_cause_o   = 32'b0;

        if (mstatus[MSTATUS_MIE]) begin
            if (enabled_irq[IRQ_MEIP]) begin
                irq_pending_o = 1'b1;
                irq_cause_o   = CAUSE_MEI;
            end else if (enabled_irq[IRQ_MSIP]) begin
                irq_pending_o = 1'b1;
                irq_cause_o   = CAUSE_MSI;
            end else if (enabled_irq[IRQ_MTIP]) begin
                irq_pending_o = 1'b1;
                irq_cause_o   = CAUSE_MTI;
            end
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            mstatus      <= 32'b0;
            mie          <= 32'b0;
            mtvec        <= 32'b0;
            mscratch     <= 32'b0;
            mepc         <= 32'b0;
            mcause       <= 32'b0;
            mtval        <= 32'b0;
            mcycle       <= 64'b0;
            minstret     <= 64'b0;
            mnstatus     <= 32'b0;
            pmpcfg0      <= 32'b0;
            pmpcfg1      <= 32'b0;
            pmpcfg2      <= 32'b0;
            pmpcfg3      <= 32'b0;
            pmpaddr0     <= 32'b0;
            pmpaddr1     <= 32'b0;
            pmpaddr2     <= 32'b0;
            pmpaddr3     <= 32'b0;
            pmpaddr4     <= 32'b0;
            pmpaddr5     <= 32'b0;
            pmpaddr6     <= 32'b0;
            pmpaddr7     <= 32'b0;
            pmpaddr8     <= 32'b0;
            pmpaddr9     <= 32'b0;
            pmpaddr10    <= 32'b0;
            pmpaddr11    <= 32'b0;
            pmpaddr12    <= 32'b0;
            pmpaddr13    <= 32'b0;
            pmpaddr14    <= 32'b0;
            pmpaddr15    <= 32'b0;
            medeleg      <= 32'b0;
            mideleg      <= 32'b0;
            mcounteren   <= 32'b0;
            current_priv <= PRIV_M;
            msip_q       <= 1'b0;
            mtip_q       <= 1'b0;
            meip_q       <= 1'b0;
        end else begin
            msip_q <= msip_i;
            mtip_q <= mtip_i;
            meip_q <= meip_i;
            mcycle <= mcycle + 64'd1;

            if (commit_i)
                minstret <= minstret + 64'd1;

            if (csr_we_i) begin
                unique case (csr_waddr_i)
                    CSR_MSTATUS: begin
                        mstatus[MSTATUS_MIE]               <= csr_wdata_i[MSTATUS_MIE];
                        mstatus[MSTATUS_MPIE]              <= csr_wdata_i[MSTATUS_MPIE];
                        mstatus[MSTATUS_MPP_H:MSTATUS_MPP_L] <= csr_wdata_i[MSTATUS_MPP_H:MSTATUS_MPP_L];
                    end
                    CSR_MIE: begin
                        mie[IRQ_MSIP] <= csr_wdata_i[IRQ_MSIP];
                        mie[IRQ_MTIP] <= csr_wdata_i[IRQ_MTIP];
                        mie[IRQ_MEIP] <= csr_wdata_i[IRQ_MEIP];
                    end
                    CSR_MTVEC:      mtvec          <= {csr_wdata_i[31:2], csr_wdata_i[1:0]};
                    CSR_MSCRATCH:   mscratch       <= csr_wdata_i;
                    CSR_MEPC:       mepc           <= {csr_wdata_i[31:2], 2'b00};
                    CSR_MCAUSE:     mcause         <= csr_wdata_i;
                    CSR_MTVAL:      mtval          <= csr_wdata_i;
                    CSR_MCYCLE:     mcycle[31:0]   <= csr_wdata_i;
                    CSR_MCYCLEH:    mcycle[63:32]  <= csr_wdata_i;
                    CSR_MINSTRET:   minstret[31:0] <= csr_wdata_i;
                    CSR_MINSTRETH:  minstret[63:32]<= csr_wdata_i;
                    CSR_PMPCFG0:    pmpcfg0        <= csr_wdata_i;
                    CSR_PMPCFG1:    pmpcfg1        <= csr_wdata_i;
                    CSR_PMPCFG2:    pmpcfg2        <= csr_wdata_i;
                    CSR_PMPCFG3:    pmpcfg3        <= csr_wdata_i;
                    CSR_PMPADDR0:   pmpaddr0       <= csr_wdata_i;
                    CSR_PMPADDR1:   pmpaddr1       <= csr_wdata_i;
                    CSR_PMPADDR2:   pmpaddr2       <= csr_wdata_i;
                    CSR_PMPADDR3:   pmpaddr3       <= csr_wdata_i;
                    CSR_PMPADDR4:   pmpaddr4       <= csr_wdata_i;
                    CSR_PMPADDR5:   pmpaddr5       <= csr_wdata_i;
                    CSR_PMPADDR6:   pmpaddr6       <= csr_wdata_i;
                    CSR_PMPADDR7:   pmpaddr7       <= csr_wdata_i;
                    CSR_PMPADDR8:   pmpaddr8       <= csr_wdata_i;
                    CSR_PMPADDR9:   pmpaddr9       <= csr_wdata_i;
                    CSR_PMPADDR10:  pmpaddr10      <= csr_wdata_i;
                    CSR_PMPADDR11:  pmpaddr11      <= csr_wdata_i;
                    CSR_PMPADDR12:  pmpaddr12      <= csr_wdata_i;
                    CSR_PMPADDR13:  pmpaddr13      <= csr_wdata_i;
                    CSR_PMPADDR14:  pmpaddr14      <= csr_wdata_i;
                    CSR_PMPADDR15:  pmpaddr15      <= csr_wdata_i;
                    CSR_MEDELEG:    medeleg        <= csr_wdata_i;
                    CSR_MIDELEG:    mideleg        <= csr_wdata_i;
                    CSR_MCOUNTEREN: mcounteren     <= csr_wdata_i;
                    CSR_MNSTATUS:   mnstatus       <= csr_wdata_i;
                    default: ;
                endcase
            end

            if (trap_enter_i) begin
                mepc   <= {trap_pc_i[31:2], 2'b00};
                mcause <= trap_is_irq_i ? (32'h8000_0000 | trap_cause_i) : trap_cause_i;
                mtval  <= trap_tval_i;

                mstatus[MSTATUS_MPIE]                <= mstatus[MSTATUS_MIE];
                mstatus[MSTATUS_MIE]                 <= 1'b0;
                mstatus[MSTATUS_MPP_H:MSTATUS_MPP_L] <= current_priv;
                current_priv                         <= PRIV_M;
            end else if (mret_i) begin
                mstatus[MSTATUS_MIE]                 <= mstatus[MSTATUS_MPIE];
                mstatus[MSTATUS_MPIE]                <= 1'b1;
                current_priv                         <= mstatus[MSTATUS_MPP_H:MSTATUS_MPP_L];
                mstatus[MSTATUS_MPP_H:MSTATUS_MPP_L] <= PRIV_U;
            end
        end
    end

endmodule
