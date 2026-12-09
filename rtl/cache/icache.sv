// =============================================================================
// icache —— 取指缓存（CPU 侧 bus_pkg，存储侧 AXI4-Lite 只读主设备）
// =============================================================================
// 组织：直接映射，NUM_LINES 行 × LINE_WORDS 字（默认 256 × 4 = 4 KB，行 16 B）。
//   地址划分： [31 : 32-TAG_W] tag | index | word | 2'b00
//
// 行为：
//   - 命中：请求握手后下一拍给出数据（1 拍命中延迟，符合总线协议第 5 条）。
//   - 缺失：从关键字开始按字回绕做 LINE_WORDS 次 AXI4-Lite 单拍读，
//           全部返回后才置 valid；关键字数据先锁存，填充完成即响应。
//   - 只有落在 [CACHE_BASE, CACHE_BASE+CACHE_SIZE) 的地址才缓存，
//     其余地址（外设 / 未映射）走单拍旁路，不占用 cache 行。
//   - RRESP 非 OKAY 时放弃填充并向 CPU 报 err，由核心转成取指访问错误。
//   - bypass_i 拉高时全部访问按旁路处理，用于对比测试和调试。
//
// 一致性：DCache 写直达完成后通过 snoop_* 通知本模块按 index 作废；
//         若该行正在填充，则填充结束时不置 valid（poison）。
// =============================================================================
module icache
    import bus_pkg::*;
    import axi_pkg::*;
#(
    parameter int          NUM_LINES  = 256,
    parameter int          LINE_WORDS = 4,
    parameter logic [31:0] CACHE_BASE = 32'h8000_0000,
    parameter logic [31:0] CACHE_SIZE = 32'h1000_0000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic        bypass_i,

    // ---------------- CPU 侧（取指总线） ----------------
    input  logic        req_valid,
    output logic        req_ready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  bus_req_t    req,          // 取指只用 addr，we/wdata/wstrb 恒为读
    /* verilator lint_on UNUSEDSIGNAL */
    output logic        rsp_valid,
    input  logic        rsp_ready,
    output bus_rsp_t    rsp,

    // ---------------- DCache 写回侦听 ----------------
    input  logic        snoop_valid_i,
    input  logic [31:0] snoop_addr_i,

    // ---------------- AXI4-Lite 读主设备 ----------------
    output logic        m_arvalid,
    input  logic        m_arready,
    output axi_ar_t     m_ar,
    input  logic        m_rvalid,
    output logic        m_rready,
    input  axi_r_t      m_r
);

    localparam int WORD_W = $clog2(LINE_WORDS);
    localparam int IDX_W  = $clog2(NUM_LINES);
    localparam int LSB    = 2 + WORD_W;             // 行内字节位宽
    localparam int TAG_W  = 32 - LSB - IDX_W;

    localparam logic [WORD_W:0] FILL_LAST = (WORD_W+1)'(LINE_WORDS - 1);

    // 地址切片函数只用到各自关心的位段
    /* verilator lint_off UNUSEDSIGNAL */
    function automatic logic [IDX_W-1:0]  idx_of (input logic [31:0] a);
        return a[LSB +: IDX_W];
    endfunction
    function automatic logic [TAG_W-1:0]  tag_of (input logic [31:0] a);
        return a[31 -: TAG_W];
    endfunction
    function automatic logic [WORD_W-1:0] word_of(input logic [31:0] a);
        return a[2 +: WORD_W];
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */
    function automatic logic cacheable(input logic [31:0] a);
        return (a & ~(CACHE_SIZE - 32'd1)) == CACHE_BASE;
    endfunction

    // ---------------------------------------------------------------- 存储阵列
    // valid 用可复位触发器；tag / data 不复位，保持异步读形式，便于以后映射 LUTRAM。
    logic [NUM_LINES-1:0] valid_q;
    logic [TAG_W-1:0]     tag_mem  [NUM_LINES];
    logic [31:0]          data_mem [NUM_LINES][LINE_WORDS];

    wire [IDX_W-1:0]  req_idx  = idx_of(req.addr);
    wire [TAG_W-1:0]  req_tag  = tag_of(req.addr);
    wire [WORD_W-1:0] req_word = word_of(req.addr);

    wire [TAG_W-1:0] rd_tag  = tag_mem[req_idx];
    wire [31:0]      rd_word = data_mem[req_idx][req_word];

    wire req_cacheable = cacheable(req.addr) && !bypass_i;
    // 同一拍收到写侦听时，这一行的旧数据已经过期，必须按缺失重新填充
    wire snoop_now     = snoop_valid_i && (idx_of(snoop_addr_i) == req_idx);
    wire hit           = req_cacheable && valid_q[req_idx] && (rd_tag == req_tag) && !snoop_now;

    // ---------------------------------------------------------------- 状态
    typedef enum logic [1:0] { S_IDLE, S_AR, S_R, S_RESP } state_e;
    state_e state_q;

    logic [31:0]      addr_q;      // 字对齐后的请求地址
    logic [IDX_W-1:0] idx_q;
    logic [TAG_W-1:0] tag_q;
    logic [WORD_W-1:0] crit_q;     // 关键字（CPU 真正要的那个字）
    logic [WORD_W-1:0] word_q;     // 当前填充的字
    logic [WORD_W:0]  cnt_q;
    logic             pass_q;      // 1 = 单拍旁路，不填充
    logic             poison_q;    // 填充期间被 DCache 写过
    logic [31:0]      rdata_q;
    logic             err_q;

    wire ar_fire = m_arvalid && m_arready;
    wire r_fire  = m_rvalid  && m_rready;

    assign req_ready = (state_q == S_IDLE);
    assign rsp_valid = (state_q == S_RESP);
    assign rsp       = '{rdata: rdata_q, err: err_q};

    assign m_arvalid = (state_q == S_AR);
    assign m_ar      = '{addr: pass_q ? addr_q : {tag_q, idx_q, word_q, 2'b00},
                         prot: AXI_PROT_DEFAULT};
    assign m_rready  = (state_q == S_R);

    wire fill_beat   = r_fire && !pass_q && (m_r.resp == RESP_OKAY);
    wire fill_done   = fill_beat && (cnt_q == FILL_LAST);
    wire snoop_hit   = snoop_valid_i && (idx_of(snoop_addr_i) == idx_q);

    // ---------------------------------------------------------------- 数据阵列写入
    always_ff @(posedge clk) begin
        if (fill_beat) data_mem[idx_q][word_q] <= m_r.data;
        if (fill_done) tag_mem[idx_q]          <= tag_q;
    end

    // ---------------------------------------------------------------- 主状态机
    always_ff @(posedge clk) begin
        if (rst) begin
            state_q  <= S_IDLE;
            valid_q  <= '0;
            addr_q   <= '0;
            idx_q    <= '0;
            tag_q    <= '0;
            crit_q   <= '0;
            word_q   <= '0;
            cnt_q    <= '0;
            pass_q   <= 1'b0;
            poison_q <= 1'b0;
            rdata_q  <= '0;
            err_q    <= 1'b0;
        end else begin
            // DCache 写直达完成：作废同 index 的行；正在填充则毒化本次填充
            if (snoop_valid_i) begin
                valid_q[idx_of(snoop_addr_i)] <= 1'b0;
                if ((state_q != S_IDLE) && !pass_q && snoop_hit) poison_q <= 1'b1;
            end

            unique case (state_q)
                S_IDLE: begin
                    if (req_valid && req_ready) begin
                        addr_q   <= {req.addr[31:2], 2'b00};
                        idx_q    <= req_idx;
                        tag_q    <= req_tag;
                        crit_q   <= req_word;
                        word_q   <= req_word;
                        cnt_q    <= '0;
                        pass_q   <= !req_cacheable;
                        poison_q <= 1'b0;
                        err_q    <= 1'b0;
                        rdata_q  <= rd_word;
                        state_q  <= hit ? S_RESP : S_AR;
                    end
                end

                S_AR: if (ar_fire) state_q <= S_R;

                S_R: begin
                    if (r_fire) begin
                        if (pass_q) begin
                            rdata_q <= m_r.data;
                            err_q   <= (m_r.resp != RESP_OKAY);
                            state_q <= S_RESP;
                        end else if (m_r.resp != RESP_OKAY) begin
                            err_q   <= 1'b1;      // 放弃填充，直接报错
                            state_q <= S_RESP;
                        end else begin
                            if (word_q == crit_q) rdata_q <= m_r.data;
                            if (fill_done) begin
                                // 同一拍被写过时也不能置 valid（本拍的 poison_q 还没生效）
                                if (!poison_q && !(snoop_valid_i && snoop_hit))
                                    valid_q[idx_q] <= 1'b1;
                                state_q <= S_RESP;
                            end else begin
                                word_q  <= word_q + 1'b1;
                                cnt_q   <= cnt_q + 1'b1;
                                state_q <= S_AR;
                            end
                        end
                    end
                end

                S_RESP: if (rsp_valid && rsp_ready) state_q <= S_IDLE;

                default: state_q <= S_IDLE;
            endcase
        end
    end

endmodule
