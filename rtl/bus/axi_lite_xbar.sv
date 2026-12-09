// =============================================================================
// axi_lite_xbar —— AXI4-Lite 互联（NM 个主设备 × NS 个从设备）
// =============================================================================
// - 地址译码：(addr & ~(SIZE-1)) == BASE，SIZE 必须是 2 的幂且 BASE 按 SIZE 对齐。
//   没有命中任何从设备的地址交给内建的默认从设备，回 DECERR。
// - 每个从设备同一时刻只服务一笔读和一笔写；主设备之间轮询仲裁，
//   授权一旦发出就保持到该笔传输的响应（R / B）握手完成，避免响应错发。
// - 读通道和写通道各自独立仲裁，一个主设备可以同时在读和写。
// - 写通道要求主设备同时拉高 AWVALID 和 WVALID 才参与仲裁（本项目的所有
//   主设备都满足），AW / W 仍按各自的 READY 独立握手。
// - 每个主设备每个通道最多一笔未完成传输，因此不需要 ID 就能把响应送回原主。
// =============================================================================
module axi_lite_xbar
    import axi_pkg::*;
#(
    parameter int                     NM   = 2,
    parameter int                     NS   = 2,
    parameter logic [NS-1:0][31:0]    BASE = '0,
    parameter logic [NS-1:0][31:0]    SIZE = '0
) (
    input  logic                clk,
    input  logic                rst,

    // ---------------- 主设备侧 ----------------
    input  logic     [NM-1:0]   m_awvalid,
    output logic     [NM-1:0]   m_awready,
    input  axi_aw_t  [NM-1:0]   m_aw,
    input  logic     [NM-1:0]   m_wvalid,
    output logic     [NM-1:0]   m_wready,
    input  axi_w_t   [NM-1:0]   m_w,
    output logic     [NM-1:0]   m_bvalid,
    input  logic     [NM-1:0]   m_bready,
    output axi_b_t   [NM-1:0]   m_b,
    input  logic     [NM-1:0]   m_arvalid,
    output logic     [NM-1:0]   m_arready,
    input  axi_ar_t  [NM-1:0]   m_ar,
    output logic     [NM-1:0]   m_rvalid,
    input  logic     [NM-1:0]   m_rready,
    output axi_r_t   [NM-1:0]   m_r,

    // ---------------- 从设备侧 ----------------
    output logic     [NS-1:0]   s_awvalid,
    input  logic     [NS-1:0]   s_awready,
    output axi_aw_t  [NS-1:0]   s_aw,
    output logic     [NS-1:0]   s_wvalid,
    input  logic     [NS-1:0]   s_wready,
    output axi_w_t   [NS-1:0]   s_w,
    input  logic     [NS-1:0]   s_bvalid,
    output logic     [NS-1:0]   s_bready,
    input  axi_b_t   [NS-1:0]   s_b,
    output logic     [NS-1:0]   s_arvalid,
    input  logic     [NS-1:0]   s_arready,
    output axi_ar_t  [NS-1:0]   s_ar,
    input  logic     [NS-1:0]   s_rvalid,
    output logic     [NS-1:0]   s_rready,
    input  axi_r_t   [NS-1:0]   s_r
);

    localparam int NT = NS + 1;                        // 含内建默认从设备
    localparam int MW = (NM > 1) ? $clog2(NM) : 1;
    localparam int SW = (NT > 1) ? $clog2(NT) : 1;
    localparam int ERR_S = NS;                         // 默认从设备编号

    // 内部从设备端口：低 NS 个接到外部，第 NS 个是 DECERR 从设备
    logic    [NT-1:0] i_awvalid, i_awready, i_wvalid, i_wready;
    logic    [NT-1:0] i_bvalid,  i_bready,  i_arvalid, i_arready;
    logic    [NT-1:0] i_rvalid,  i_rready;
    // 默认从设备（第 NS 个）的 payload 由内部常量驱动，仲裁写进去的值不会被用到
    /* verilator lint_off UNUSEDSIGNAL */
    axi_aw_t [NT-1:0] i_aw;
    axi_w_t  [NT-1:0] i_w;
    axi_b_t  [NT-1:0] i_b;
    axi_ar_t [NT-1:0] i_ar;
    axi_r_t  [NT-1:0] i_r;
    /* verilator lint_on UNUSEDSIGNAL */

    assign s_awvalid          = i_awvalid[NS-1:0];
    assign s_aw               = i_aw[NS-1:0];
    assign s_wvalid           = i_wvalid[NS-1:0];
    assign s_w                = i_w[NS-1:0];
    assign s_bready           = i_bready[NS-1:0];
    assign s_arvalid          = i_arvalid[NS-1:0];
    assign s_ar               = i_ar[NS-1:0];
    assign s_rready           = i_rready[NS-1:0];

    assign i_awready[NS-1:0]  = s_awready;
    assign i_wready[NS-1:0]   = s_wready;
    assign i_bvalid[NS-1:0]   = s_bvalid;
    assign i_b[NS-1:0]        = s_b;
    assign i_arready[NS-1:0]  = s_arready;
    assign i_rvalid[NS-1:0]   = s_rvalid;
    assign i_r[NS-1:0]        = s_r;

    // ---------------------------------------------------------------- 地址译码
    function automatic logic [SW-1:0] decode(input logic [31:0] addr);
        for (int i = 0; i < NS; i++)
            if ((addr & ~(SIZE[i] - 32'd1)) == BASE[i]) return SW'(i);
        return SW'(ERR_S);
    endfunction

    logic [SW-1:0] dec_r [NM];
    logic [SW-1:0] dec_w [NM];

    always_comb begin
        for (int m = 0; m < NM; m++) begin
            dec_r[m] = decode(m_ar[m].addr);
            dec_w[m] = decode(m_aw[m].addr);
        end
    end

    // ---------------------------------------------------------------- 仲裁状态
    logic [NT-1:0]          rd_busy_q;    // 已收到 AR，等 R 握手
    logic [MW-1:0]          rd_owner_q [NT];
    logic [MW-1:0]          rd_rr_q    [NT];

    logic [NT-1:0]          wr_busy_q;    // 已授权，等 B 握手
    logic [MW-1:0]          wr_owner_q [NT];
    logic [MW-1:0]          wr_rr_q    [NT];
    logic [NT-1:0]          aw_sent_q, w_sent_q;

    // 组合仲裁结果
    logic [NT-1:0]          rd_any, rd_act, wr_any, wr_act;
    logic [MW-1:0]          rd_sel [NT], rd_owner [NT];
    logic [MW-1:0]          wr_sel [NT], wr_owner [NT];

    // ---------------------------------------------------------------- 通道选择
    // 仲裁和每个通道的选通分成独立的 always_comb，避免 Verilator 把整块
    // 组合逻辑当成一个节点而产生假的组合环。
    always_comb begin
        for (int s = 0; s < NT; s++) begin
            // -------- 读仲裁：从上次服务的下一个主设备开始轮询
            rd_any[s] = 1'b0;
            rd_sel[s] = rd_rr_q[s];
            for (int k = 0; k < NM; k++) begin
                int idx;
                idx = int'(rd_rr_q[s]) + k;
                if (idx >= NM) idx -= NM;
                if (!rd_any[s] && m_arvalid[idx] && (dec_r[idx] == SW'(s))) begin
                    rd_any[s] = 1'b1;
                    rd_sel[s] = MW'(idx);
                end
            end
            rd_act[s]   = rd_busy_q[s] || rd_any[s];
            rd_owner[s] = rd_busy_q[s] ? rd_owner_q[s] : rd_sel[s];

            // -------- 写仲裁：AW 和 W 都有效才参与
            wr_any[s] = 1'b0;
            wr_sel[s] = wr_rr_q[s];
            for (int k = 0; k < NM; k++) begin
                int idx;
                idx = int'(wr_rr_q[s]) + k;
                if (idx >= NM) idx -= NM;
                if (!wr_any[s] && m_awvalid[idx] && m_wvalid[idx] &&
                    (dec_w[idx] == SW'(s))) begin
                    wr_any[s] = 1'b1;
                    wr_sel[s] = MW'(idx);
                end
            end
            wr_act[s]   = wr_busy_q[s] || wr_any[s];
            wr_owner[s] = wr_busy_q[s] ? wr_owner_q[s] : wr_sel[s];
        end
    end

    // -------- AR
    always_comb begin
        m_arready = '0;
        i_arvalid = '0;
        i_ar      = '0;
        for (int s = 0; s < NT; s++) begin
            if (rd_act[s]) begin
                i_arvalid[s]           = m_arvalid[rd_owner[s]];
                i_ar[s]                = m_ar[rd_owner[s]];
                m_arready[rd_owner[s]] = i_arready[s];
            end
        end
    end

    // -------- R
    always_comb begin
        m_rvalid = '0;
        m_r      = '0;
        i_rready = '0;
        for (int s = 0; s < NT; s++) begin
            if (rd_busy_q[s]) begin
                m_rvalid[rd_owner_q[s]] = i_rvalid[s];
                m_r[rd_owner_q[s]]      = i_r[s];
                i_rready[s]             = m_rready[rd_owner_q[s]];
            end
        end
    end

    // -------- AW
    always_comb begin
        m_awready = '0;
        i_awvalid = '0;
        i_aw      = '0;
        for (int s = 0; s < NT; s++) begin
            if (wr_act[s]) begin
                i_awvalid[s]           = m_awvalid[wr_owner[s]] && !aw_sent_q[s];
                i_aw[s]                = m_aw[wr_owner[s]];
                m_awready[wr_owner[s]] = i_awready[s] && !aw_sent_q[s];
            end
        end
    end

    // -------- W
    always_comb begin
        m_wready = '0;
        i_wvalid = '0;
        i_w      = '0;
        for (int s = 0; s < NT; s++) begin
            if (wr_act[s]) begin
                i_wvalid[s]          = m_wvalid[wr_owner[s]] && !w_sent_q[s];
                i_w[s]               = m_w[wr_owner[s]];
                m_wready[wr_owner[s]] = i_wready[s] && !w_sent_q[s];
            end
        end
    end

    // -------- B
    always_comb begin
        m_bvalid = '0;
        m_b      = '0;
        i_bready = '0;
        for (int s = 0; s < NT; s++) begin
            if (wr_busy_q[s]) begin
                m_bvalid[wr_owner_q[s]] = i_bvalid[s];
                m_b[wr_owner_q[s]]      = i_b[s];
                i_bready[s]             = m_bready[wr_owner_q[s]];
            end
        end
    end

    // ---------------------------------------------------------------- 时序
    always_ff @(posedge clk) begin
        if (rst) begin
            rd_busy_q <= '0;
            wr_busy_q <= '0;
            aw_sent_q <= '0;
            w_sent_q  <= '0;
            for (int s = 0; s < NT; s++) begin
                rd_owner_q[s] <= '0;
                wr_owner_q[s] <= '0;
                rd_rr_q[s]    <= '0;
                wr_rr_q[s]    <= '0;
            end
        end else begin
            for (int s = 0; s < NT; s++) begin
                // -------- 读
                if (!rd_busy_q[s] && i_arvalid[s] && i_arready[s]) begin
                    rd_busy_q[s]  <= 1'b1;
                    rd_owner_q[s] <= rd_sel[s];
                    rd_rr_q[s]    <= (rd_sel[s] == MW'(NM-1)) ? '0 : rd_sel[s] + 1'b1;
                end else if (rd_busy_q[s] && i_rvalid[s] && i_rready[s]) begin
                    rd_busy_q[s] <= 1'b0;
                end

                // -------- 写
                if (!wr_busy_q[s] && wr_any[s]) begin
                    wr_busy_q[s]  <= 1'b1;
                    wr_owner_q[s] <= wr_sel[s];
                    wr_rr_q[s]    <= (wr_sel[s] == MW'(NM-1)) ? '0 : wr_sel[s] + 1'b1;
                end else if (wr_busy_q[s] && i_bvalid[s] && i_bready[s]) begin
                    wr_busy_q[s] <= 1'b0;
                end

                if (i_awvalid[s] && i_awready[s]) aw_sent_q[s] <= 1'b1;
                if (i_wvalid[s]  && i_wready[s])  w_sent_q[s]  <= 1'b1;
                if (wr_busy_q[s] && i_bvalid[s] && i_bready[s]) begin
                    aw_sent_q[s] <= 1'b0;
                    w_sent_q[s]  <= 1'b0;
                end
            end
        end
    end

    // ---------------------------------------------------------------- 默认从设备
    // 未映射地址：读回 DECERR，写回 DECERR，数据为 0。
    logic err_rvalid_q, err_bvalid_q, err_aw_q, err_w_q;

    wire err_ar_fire = i_arvalid[ERR_S] && i_arready[ERR_S];
    wire err_aw_fire = i_awvalid[ERR_S] && i_awready[ERR_S];
    wire err_w_fire  = i_wvalid[ERR_S]  && i_wready[ERR_S];

    assign i_arready[ERR_S] = !err_rvalid_q;
    assign i_rvalid[ERR_S]  = err_rvalid_q;
    assign i_r[ERR_S]       = '{data: '0, resp: RESP_DECERR};

    assign i_awready[ERR_S] = !err_bvalid_q && !err_aw_q;
    assign i_wready[ERR_S]  = !err_bvalid_q && !err_w_q;
    assign i_bvalid[ERR_S]  = err_bvalid_q;
    assign i_b[ERR_S]       = '{resp: RESP_DECERR};

    always_ff @(posedge clk) begin
        if (rst) begin
            err_rvalid_q <= 1'b0;
            err_bvalid_q <= 1'b0;
            err_aw_q     <= 1'b0;
            err_w_q      <= 1'b0;
        end else begin
            if (err_rvalid_q && i_rready[ERR_S]) err_rvalid_q <= 1'b0;
            if (err_ar_fire)                     err_rvalid_q <= 1'b1;

            if (err_bvalid_q && i_bready[ERR_S]) err_bvalid_q <= 1'b0;
            if (err_aw_fire)                     err_aw_q     <= 1'b1;
            if (err_w_fire)                      err_w_q      <= 1'b1;
            if ((err_aw_q || err_aw_fire) && (err_w_q || err_w_fire)) begin
                err_bvalid_q <= 1'b1;
                err_aw_q     <= 1'b0;
                err_w_q      <= 1'b0;
            end
        end
    end

endmodule
