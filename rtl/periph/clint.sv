// =============================================================================
// clint —— 核心本地中断控制器（SiFive 标准寄存器布局）
// =============================================================================
//   +0x0000  msip        bit0 = 软件中断挂起
//   +0x4000  mtimecmp    低 32 位
//   +0x4004  mtimecmp    高 32 位
//   +0xBFF8  mtime       低 32 位
//   +0xBFFC  mtime       高 32 位
//
// mtime 每 TICK_DIV 个时钟周期加 1。
// =============================================================================
module clint
    import bus_pkg::*;
#(
    parameter int TICK_DIV = 1
) (
    input  logic        clk,
    input  logic        rst,

    input  logic        req_valid,
    output logic        req_ready,
    input  bus_req_t    req,
    output logic        rsp_valid,
    input  logic        rsp_ready,
    output bus_rsp_t    rsp,

    output logic        irq_timer_o,
    output logic        irq_soft_o,
    output logic [63:0] mtime_o
);

    localparam logic [15:0] MSIP_OFF       = 16'h0000;
    localparam logic [15:0] MTIMECMP_LO    = 16'h4000;
    localparam logic [15:0] MTIMECMP_HI    = 16'h4004;
    localparam logic [15:0] MTIME_LO       = 16'hBFF8;
    localparam logic [15:0] MTIME_HI       = 16'hBFFC;

    logic        msip_q;
    logic [63:0] mtime_q;
    logic [63:0] mtimecmp_q;
    int unsigned div_q;

    logic        rsp_valid_q;
    logic [31:0] rdata_q;

    wire         req_fire = req_valid && req_ready;
    wire  [15:0] off      = req.addr[15:0];

    function automatic logic [31:0] merge(input logic [31:0] old,
                                          input logic [31:0] wdata,
                                          input logic [3:0]  wstrb);
        for (int b = 0; b < 4; b++)
            if (wstrb[b]) old[b*8 +: 8] = wdata[b*8 +: 8];
        return old;
    endfunction

    assign req_ready = !rsp_valid_q;
    assign rsp_valid = rsp_valid_q;
    assign rsp.rdata = rdata_q;
    assign rsp.err   = 1'b0;

    always_ff @(posedge clk) begin
        if (rst) begin
            msip_q      <= 1'b0;
            mtime_q     <= '0;
            mtimecmp_q  <= '1;
            div_q       <= 0;
            rsp_valid_q <= 1'b0;
            rdata_q     <= '0;
        end else begin
            // ---------------- mtime 计数
            if (div_q == 32'(TICK_DIV - 1)) begin
                div_q   <= 0;
                mtime_q <= mtime_q + 64'd1;
            end else begin
                div_q   <= div_q + 1;
            end

            // ---------------- 总线访问
            if (rsp_valid_q && rsp_ready)
                rsp_valid_q <= 1'b0;

            if (req_fire) begin
                rsp_valid_q <= 1'b1;
                unique case (off)
                    MSIP_OFF:    rdata_q <= {31'd0, msip_q};
                    MTIMECMP_LO: rdata_q <= mtimecmp_q[31:0];
                    MTIMECMP_HI: rdata_q <= mtimecmp_q[63:32];
                    MTIME_LO:    rdata_q <= mtime_q[31:0];
                    MTIME_HI:    rdata_q <= mtime_q[63:32];
                    default:     rdata_q <= '0;
                endcase
                if (req.we) begin
                    unique case (off)
                        MSIP_OFF:    if (req.wstrb[0]) msip_q <= req.wdata[0];
                        MTIMECMP_LO: mtimecmp_q[31:0]  <= merge(mtimecmp_q[31:0],  req.wdata, req.wstrb);
                        MTIMECMP_HI: mtimecmp_q[63:32] <= merge(mtimecmp_q[63:32], req.wdata, req.wstrb);
                        MTIME_LO:    mtime_q[31:0]     <= merge(mtime_q[31:0],     req.wdata, req.wstrb);
                        MTIME_HI:    mtime_q[63:32]    <= merge(mtime_q[63:32],    req.wdata, req.wstrb);
                        default: ;
                    endcase
                end
            end
        end
    end

    assign irq_timer_o = (mtime_q >= mtimecmp_q);
    assign irq_soft_o  = msip_q;
    assign mtime_o     = mtime_q;

endmodule
