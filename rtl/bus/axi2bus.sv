// =============================================================================
// axi2bus —— AXI4-Lite 从设备 转 bus_pkg 主设备（外设桥）
// =============================================================================
// 把互联下发的 AXI4-Lite 单拍访问翻译成外设用的 req/rsp 握手：
//   AR        -> req(we=0)，rsp -> R
//   AW + W    -> req(we=1)，rsp -> B
// 同一时刻只有一笔未完成传输（外设侧 bus_decoder 的限制），同拍读写冲突时写优先。
// err=1 映射成 SLVERR。
// =============================================================================
module axi2bus
    import bus_pkg::*;
    import axi_pkg::*;
(
    input  logic     clk,
    input  logic     rst,

    // ---------------- AXI4-Lite 从设备 ----------------
    input  logic     s_awvalid,
    output logic     s_awready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  axi_aw_t  s_aw,          // prot 忽略
    /* verilator lint_on UNUSEDSIGNAL */
    input  logic     s_wvalid,
    output logic     s_wready,
    input  axi_w_t   s_w,
    output logic     s_bvalid,
    input  logic     s_bready,
    output axi_b_t   s_b,
    input  logic     s_arvalid,
    output logic     s_arready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  axi_ar_t  s_ar,          // prot 忽略
    /* verilator lint_on UNUSEDSIGNAL */
    output logic     s_rvalid,
    input  logic     s_rready,
    output axi_r_t   s_r,

    // ---------------- bus_pkg 主设备 ----------------
    output logic     m_req_valid,
    input  logic     m_req_ready,
    output bus_req_t m_req,
    input  logic     m_rsp_valid,
    output logic     m_rsp_ready,
    input  bus_rsp_t m_rsp
);

    typedef enum logic [1:0] { S_IDLE, S_REQ, S_WAIT, S_RESP } state_e;
    state_e state_q;

    logic        we_q;
    logic [31:0] addr_q;
    logic [31:0] wdata_q;
    logic [3:0]  wstrb_q;
    logic [31:0] rdata_q;
    logic        err_q;

    // 写要求 AW 和 W 同拍有效，两者也同拍握手，避免维护半笔写状态
    wire wr_req = s_awvalid && s_wvalid;

    assign s_arready = (state_q == S_IDLE) && !wr_req;
    assign s_awready = (state_q == S_IDLE) && s_wvalid;
    assign s_wready  = (state_q == S_IDLE) && s_awvalid;

    assign s_rvalid = (state_q == S_RESP) && !we_q;
    assign s_r      = '{data: rdata_q, resp: err_q ? RESP_SLVERR : RESP_OKAY};
    assign s_bvalid = (state_q == S_RESP) && we_q;
    assign s_b      = '{resp: err_q ? RESP_SLVERR : RESP_OKAY};

    assign m_req_valid = (state_q == S_REQ);
    assign m_req       = '{addr: addr_q, we: we_q, wdata: wdata_q, wstrb: wstrb_q};
    assign m_rsp_ready = (state_q == S_WAIT);

    wire resp_fire = we_q ? (s_bvalid && s_bready) : (s_rvalid && s_rready);

    always_ff @(posedge clk) begin
        if (rst) begin
            state_q <= S_IDLE;
            we_q    <= 1'b0;
            addr_q  <= '0;
            wdata_q <= '0;
            wstrb_q <= '0;
            rdata_q <= '0;
            err_q   <= 1'b0;
        end else begin
            unique case (state_q)
                S_IDLE: begin
                    if (wr_req) begin
                        we_q    <= 1'b1;
                        addr_q  <= {s_aw.addr[31:2], 2'b00};
                        wdata_q <= s_w.data;
                        wstrb_q <= s_w.strb;
                        state_q <= S_REQ;
                    end else if (s_arvalid && s_arready) begin
                        we_q    <= 1'b0;
                        addr_q  <= {s_ar.addr[31:2], 2'b00};
                        wdata_q <= '0;
                        wstrb_q <= '0;
                        state_q <= S_REQ;
                    end
                end

                S_REQ:  if (m_req_valid && m_req_ready) state_q <= S_WAIT;

                S_WAIT: if (m_rsp_valid && m_rsp_ready) begin
                    rdata_q <= m_rsp.rdata;
                    err_q   <= m_rsp.err;
                    state_q <= S_RESP;
                end

                S_RESP: if (resp_fire) state_q <= S_IDLE;

                default: state_q <= S_IDLE;
            endcase
        end
    end

endmodule
