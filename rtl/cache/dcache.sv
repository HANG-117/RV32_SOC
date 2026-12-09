// =============================================================================
// dcache —— 数据缓存（CPU 侧 bus_pkg，存储侧 AXI4-Lite 读写主设备）
// =============================================================================
// 组织：直接映射，NUM_LINES 行 × LINE_WORDS 字（默认 256 × 4 = 4 KB，行 16 B）。
//
// 写策略：写直达 + 写不分配（write-through, no-write-allocate）
//   - 写命中：等 B 响应确认写入成功后，同步更新 cache 行内对应的字（按 wstrb 合并）。
//   - 写缺失：只写存储，不分配行。
//   - 写完成（B 握手且 OKAY）时向 ICache 发一拍 snoop，保证取指看到新数据。
//   选写直达是为了让 MMIO 语义天然正确，也避免脏行回写与 AXI 写通道的额外状态。
//
// 读策略：读分配
//   - 命中：请求握手后下一拍给出数据。
//   - 缺失：从关键字开始回绕做 LINE_WORDS 次 AXI4-Lite 单拍读填充整行。
//
// 只有落在 [CACHE_BASE, CACHE_BASE+CACHE_SIZE) 的地址才缓存；外设和未映射地址
// 走单拍旁路，读写都不分配行，RRESP/BRESP 非 OKAY 时向 CPU 报 err。
// bypass_i 拉高时全部访问按旁路处理。
// =============================================================================
module dcache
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

    // ---------------- CPU 侧（数据总线） ----------------
    input  logic        req_valid,
    output logic        req_ready,
    input  bus_req_t    req,
    output logic        rsp_valid,
    input  logic        rsp_ready,
    output bus_rsp_t    rsp,

    // ---------------- 给 ICache 的写侦听 ----------------
    output logic        snoop_valid_o,
    output logic [31:0] snoop_addr_o,

    // ---------------- AXI4-Lite 主设备 ----------------
    output logic        m_awvalid,
    input  logic        m_awready,
    output axi_aw_t     m_aw,
    output logic        m_wvalid,
    input  logic        m_wready,
    output axi_w_t      m_w,
    input  logic        m_bvalid,
    output logic        m_bready,
    input  axi_b_t      m_b,
    output logic        m_arvalid,
    input  logic        m_arready,
    output axi_ar_t     m_ar,
    input  logic        m_rvalid,
    output logic        m_rready,
    input  axi_r_t      m_r
);

    localparam int WORD_W = $clog2(LINE_WORDS);
    localparam int IDX_W  = $clog2(NUM_LINES);
    localparam int LSB    = 2 + WORD_W;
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
    function automatic logic [31:0] merge(input logic [31:0] old,
                                          input logic [31:0] wdata,
                                          input logic [3:0]  wstrb);
        for (int b = 0; b < 4; b++)
            if (wstrb[b]) old[b*8 +: 8] = wdata[b*8 +: 8];
        return old;
    endfunction

    // ---------------------------------------------------------------- 存储阵列
    logic [NUM_LINES-1:0] valid_q;
    logic [TAG_W-1:0]     tag_mem  [NUM_LINES];
    logic [31:0]          data_mem [NUM_LINES][LINE_WORDS];

    wire [IDX_W-1:0]  req_idx  = idx_of(req.addr);
    wire [TAG_W-1:0]  req_tag  = tag_of(req.addr);
    wire [WORD_W-1:0] req_word = word_of(req.addr);

    wire [TAG_W-1:0] rd_tag  = tag_mem[req_idx];
    wire [31:0]      rd_word = data_mem[req_idx][req_word];

    wire req_cacheable = cacheable(req.addr) && !bypass_i;
    wire hit           = req_cacheable && valid_q[req_idx] && (rd_tag == req_tag);

    // ---------------------------------------------------------------- 状态
    typedef enum logic [2:0] { S_IDLE, S_AR, S_R, S_WR, S_B, S_RESP } state_e;
    state_e state_q;

    logic [31:0]       addr_q;
    logic [IDX_W-1:0]  idx_q;
    logic [TAG_W-1:0]  tag_q;
    logic [WORD_W-1:0] crit_q;
    logic [WORD_W-1:0] word_q;
    logic [WORD_W:0]   cnt_q;
    logic              pass_q;
    logic              hit_q;      // 写命中：B 成功后更新行
    logic [31:0]       wdata_q;
    logic [3:0]        wstrb_q;
    logic              aw_sent_q, w_sent_q;
    logic [31:0]       rdata_q;
    logic              err_q;

    wire ar_fire = m_arvalid && m_arready;
    wire r_fire  = m_rvalid  && m_rready;
    wire aw_fire = m_awvalid && m_awready;
    wire w_fire  = m_wvalid  && m_wready;
    wire b_fire  = m_bvalid  && m_bready;

    assign req_ready = (state_q == S_IDLE);
    assign rsp_valid = (state_q == S_RESP);
    assign rsp       = '{rdata: rdata_q, err: err_q};

    // -------- AXI 读通道
    assign m_arvalid = (state_q == S_AR);
    assign m_ar      = '{addr: pass_q ? addr_q : {tag_q, idx_q, word_q, 2'b00},
                         prot: AXI_PROT_DEFAULT};
    assign m_rready  = (state_q == S_R);

    // -------- AXI 写通道
    assign m_awvalid = (state_q == S_WR) && !aw_sent_q;
    assign m_aw      = '{addr: addr_q, prot: AXI_PROT_DEFAULT};
    assign m_wvalid  = (state_q == S_WR) && !w_sent_q;
    assign m_w       = '{data: wdata_q, strb: wstrb_q};
    assign m_bready  = (state_q == S_B);

    wire fill_beat  = r_fire && !pass_q && (m_r.resp == RESP_OKAY);
    wire fill_done  = fill_beat && (cnt_q == FILL_LAST);
    wire store_done = b_fire && (m_b.resp == RESP_OKAY);

    // 写命中合并用的行内旧值，按当前事务的 index/word 读取
    wire [31:0] cur_word = data_mem[idx_q][word_q];

    // 写完成才侦听：此时存储已经更新，ICache 要么作废已缓存的行，
    // 要么毒化正在进行的填充，不会留下旧指令。
    assign snoop_valid_o = store_done && cacheable(addr_q);
    assign snoop_addr_o  = addr_q;

    // ---------------------------------------------------------------- 数据阵列写入
    always_ff @(posedge clk) begin
        if (fill_beat)            data_mem[idx_q][word_q] <= m_r.data;
        if (fill_done)            tag_mem[idx_q]          <= tag_q;
        if (store_done && hit_q)  data_mem[idx_q][word_q] <= merge(cur_word, wdata_q, wstrb_q);
    end

    // ---------------------------------------------------------------- 主状态机
    always_ff @(posedge clk) begin
        if (rst) begin
            state_q   <= S_IDLE;
            valid_q   <= '0;
            addr_q    <= '0;
            idx_q     <= '0;
            tag_q     <= '0;
            crit_q    <= '0;
            word_q    <= '0;
            cnt_q     <= '0;
            pass_q    <= 1'b0;
            hit_q     <= 1'b0;
            wdata_q   <= '0;
            wstrb_q   <= '0;
            aw_sent_q <= 1'b0;
            w_sent_q  <= 1'b0;
            rdata_q   <= '0;
            err_q     <= 1'b0;
        end else begin
            unique case (state_q)
                S_IDLE: begin
                    if (req_valid && req_ready) begin
                        addr_q  <= {req.addr[31:2], 2'b00};
                        idx_q   <= req_idx;
                        tag_q   <= req_tag;
                        crit_q  <= req_word;
                        word_q  <= req_word;
                        cnt_q   <= '0;
                        pass_q  <= !req_cacheable;
                        hit_q   <= hit;
                        wdata_q <= req.wdata;
                        wstrb_q <= req.wstrb;
                        err_q   <= 1'b0;
                        rdata_q <= rd_word;
                        if (req.we) begin
                            aw_sent_q <= 1'b0;
                            w_sent_q  <= 1'b0;
                            state_q   <= S_WR;
                        end else begin
                            state_q <= hit ? S_RESP : S_AR;
                        end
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
                            err_q   <= 1'b1;
                            state_q <= S_RESP;
                        end else begin
                            if (word_q == crit_q) rdata_q <= m_r.data;
                            if (fill_done) begin
                                valid_q[idx_q] <= 1'b1;
                                state_q        <= S_RESP;
                            end else begin
                                word_q  <= word_q + 1'b1;
                                cnt_q   <= cnt_q + 1'b1;
                                state_q <= S_AR;
                            end
                        end
                    end
                end

                S_WR: begin
                    if (aw_fire) aw_sent_q <= 1'b1;
                    if (w_fire)  w_sent_q  <= 1'b1;
                    if ((aw_sent_q || aw_fire) && (w_sent_q || w_fire)) state_q <= S_B;
                end

                S_B: begin
                    if (b_fire) begin
                        err_q   <= (m_b.resp != RESP_OKAY);
                        state_q <= S_RESP;
                    end
                end

                S_RESP: if (rsp_valid && rsp_ready) state_q <= S_IDLE;

                default: state_q <= S_IDLE;
            endcase
        end
    end

endmodule
