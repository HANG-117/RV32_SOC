// =============================================================================
// bus_decoder —— 1 个 master 到 N 个 slave 的地址译码器
// =============================================================================
// - 同一时刻只允许一笔未完成的传输，保证响应按顺序返回。
// - 地址没有命中任何 slave 时，由译码器自己回一个 err=1 的响应。
// - 命中条件：(addr & ~(SIZE-1)) == BASE，SIZE 必须是 2 的幂且 BASE 按 SIZE 对齐。
// =============================================================================
module bus_decoder
    import bus_pkg::*;
#(
    parameter int                          N     = 1,
    parameter logic [N-1:0][31:0]          BASE  = '0,
    parameter logic [N-1:0][31:0]          SIZE  = '0
) (
    input  logic                clk,
    input  logic                rst,

    // master 端
    input  logic                m_req_valid,
    output logic                m_req_ready,
    input  bus_req_t            m_req,
    output logic                m_rsp_valid,
    input  logic                m_rsp_ready,
    output bus_rsp_t            m_rsp,

    // slave 端
    output logic     [N-1:0]    s_req_valid,
    input  logic     [N-1:0]    s_req_ready,
    output bus_req_t            s_req,
    input  logic     [N-1:0]    s_rsp_valid,
    output logic     [N-1:0]    s_rsp_ready,
    input  bus_rsp_t [N-1:0]    s_rsp
);

    localparam int SW = (N > 1) ? $clog2(N) : 1;

    // ---------------------------------------------------------------- 地址命中
    logic          hit;
    logic [SW-1:0] hit_idx;

    always_comb begin
        hit     = 1'b0;
        hit_idx = '0;
        for (int i = 0; i < N; i++) begin
            if (!hit && ((m_req.addr & ~(SIZE[i] - 32'd1)) == BASE[i])) begin
                hit     = 1'b1;
                hit_idx = SW'(i);
            end
        end
    end

    // ---------------------------------------------------------------- 状态
    logic          busy_q;     // 有一笔传输在等响应
    logic          err_q;      // 当前传输是未映射地址
    logic [SW-1:0] sel_q;      // 当前传输的 slave 编号

    wire req_fire = m_req_valid && m_req_ready;
    wire rsp_fire = m_rsp_valid && m_rsp_ready;

    always_ff @(posedge clk) begin
        if (rst) begin
            busy_q <= 1'b0;
            err_q  <= 1'b0;
            sel_q  <= '0;
        end else if (req_fire) begin
            busy_q <= 1'b1;
            err_q  <= !hit;
            sel_q  <= hit_idx;
        end else if (rsp_fire) begin
            busy_q <= 1'b0;
            err_q  <= 1'b0;
        end
    end

    // ---------------------------------------------------------------- 请求通道
    assign s_req = m_req;

    always_comb begin
        s_req_valid = '0;
        m_req_ready = 1'b0;
        if (!busy_q) begin
            if (hit) begin
                s_req_valid[hit_idx] = m_req_valid;
                m_req_ready          = s_req_ready[hit_idx];
            end else begin
                m_req_ready          = 1'b1;   // 未映射地址：直接接收，下一拍回错误
            end
        end
    end

    // ---------------------------------------------------------------- 响应通道
    always_comb begin
        s_rsp_ready = '0;
        m_rsp_valid = 1'b0;
        m_rsp       = '0;
        if (busy_q) begin
            if (err_q) begin
                m_rsp_valid = 1'b1;
                m_rsp.err   = 1'b1;
            end else begin
                m_rsp_valid        = s_rsp_valid[sel_q];
                m_rsp              = s_rsp[sel_q];
                s_rsp_ready[sel_q] = m_rsp_ready;
            end
        end
    end

endmodule
