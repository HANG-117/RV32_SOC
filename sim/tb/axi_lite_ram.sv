// =============================================================================
// axi_lite_ram —— 统一内存的 AXI4-Lite 从设备（仿真模型）
// =============================================================================
// 存储在 C++ 侧（sim/csrc/memory.cpp），通过 DPI 读写，和 ELF 加载共用同一块内存。
//
// 延迟：请求握手完成后等 latency 个周期再给响应（latency=0 时下一拍响应），
//       和原 sim_mem_port 的语义一致：
//   +mem_latency=N        固定延迟 N
//   +mem_latency_rand=N   在 [0, N] 之间随机延迟
//
// 读通道和写通道各有一笔未完成传输，可以同时进行。
// =============================================================================
module axi_lite_ram
    import axi_pkg::*;
(
    input  logic    clk,
    input  logic    rst,

    input  logic    s_awvalid,
    output logic    s_awready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  axi_aw_t s_aw,          // prot 忽略
    /* verilator lint_on UNUSEDSIGNAL */
    input  logic    s_wvalid,
    output logic    s_wready,
    input  axi_w_t  s_w,
    output logic    s_bvalid,
    input  logic    s_bready,
    output axi_b_t  s_b,
    input  logic    s_arvalid,
    output logic    s_arready,
    /* verilator lint_off UNUSEDSIGNAL */
    input  axi_ar_t s_ar,          // prot 忽略
    /* verilator lint_on UNUSEDSIGNAL */
    output logic    s_rvalid,
    input  logic    s_rready,
    output axi_r_t  s_r
);

    import "DPI-C" function int unsigned dpi_mem_read (input int unsigned addr);
    import "DPI-C" function void         dpi_mem_write(input int unsigned addr,
                                                       input int unsigned data,
                                                       input byte unsigned strb);
    import "DPI-C" function bit          dpi_mem_valid(input int unsigned addr);

    int unsigned fixed_lat;
    int unsigned rand_lat;

    initial begin
        if (!$value$plusargs("mem_latency=%d", fixed_lat))      fixed_lat = 0;
        if (!$value$plusargs("mem_latency_rand=%d", rand_lat))  rand_lat  = 0;
    end

    function automatic int unsigned next_latency();
        if (rand_lat != 0) return $urandom_range(rand_lat, 0);
        return fixed_lat;
    endfunction

    // ---------------------------------------------------------------- 读通道
    typedef enum logic [1:0] { R_IDLE, R_WAIT, R_RESP } rstate_e;
    rstate_e     rstate_q;
    int unsigned rcnt_q;
    axi_r_t      rdata_q;

    wire ar_fire = s_arvalid && s_arready;

    assign s_arready = (rstate_q == R_IDLE);
    assign s_rvalid  = (rstate_q == R_RESP);
    assign s_r       = rdata_q;

    always_ff @(posedge clk) begin
        int unsigned lat;
        if (rst) begin
            rstate_q <= R_IDLE;
            rcnt_q   <= 0;
            rdata_q  <= '0;
        end else begin
            unique case (rstate_q)
                R_IDLE: if (ar_fire) begin
                    if (!dpi_mem_valid(s_ar.addr))
                        rdata_q <= '{data: '0, resp: RESP_SLVERR};
                    else
                        rdata_q <= '{data: dpi_mem_read(s_ar.addr), resp: RESP_OKAY};
                    lat      = next_latency();
                    rcnt_q   <= lat;
                    rstate_q <= (lat == 0) ? R_RESP : R_WAIT;
                end
                R_WAIT: begin
                    if (rcnt_q <= 1) rstate_q <= R_RESP;
                    rcnt_q <= rcnt_q - 1;
                end
                R_RESP: if (s_rready) rstate_q <= R_IDLE;
                default: rstate_q <= R_IDLE;
            endcase
        end
    end

    // ---------------------------------------------------------------- 写通道
    typedef enum logic [1:0] { W_IDLE, W_WAIT, W_RESP } wstate_e;
    wstate_e     wstate_q;
    int unsigned wcnt_q;
    logic        aw_got_q, w_got_q;
    logic [31:0] waddr_q, wdata_q;
    logic [3:0]  wstrb_q;
    logic        werr_q;

    wire aw_fire = s_awvalid && s_awready;
    wire w_fire  = s_wvalid  && s_wready;
    wire wr_done = (aw_got_q || aw_fire) && (w_got_q || w_fire);

    assign s_awready = (wstate_q == W_IDLE) && !aw_got_q;
    assign s_wready  = (wstate_q == W_IDLE) && !w_got_q;
    assign s_bvalid  = (wstate_q == W_RESP);
    assign s_b       = '{resp: werr_q ? RESP_SLVERR : RESP_OKAY};

    always_ff @(posedge clk) begin
        int unsigned  lat;
        logic [31:0]  a;
        logic [31:0]  d;
        logic [3:0]   s;
        if (rst) begin
            wstate_q <= W_IDLE;
            wcnt_q   <= 0;
            aw_got_q <= 1'b0;
            w_got_q  <= 1'b0;
            waddr_q  <= '0;
            wdata_q  <= '0;
            wstrb_q  <= '0;
            werr_q   <= 1'b0;
        end else begin
            unique case (wstate_q)
                W_IDLE: begin
                    if (aw_fire) begin
                        aw_got_q <= 1'b1;
                        waddr_q  <= {s_aw.addr[31:2], 2'b00};
                    end
                    if (w_fire) begin
                        w_got_q <= 1'b1;
                        wdata_q <= s_w.data;
                        wstrb_q <= s_w.strb;
                    end
                    if (wr_done) begin
                        // AW / W 都到齐才真正写入
                        a = aw_fire ? {s_aw.addr[31:2], 2'b00} : waddr_q;
                        d = w_fire  ? s_w.data : wdata_q;
                        s = w_fire  ? s_w.strb : wstrb_q;
                        werr_q <= !dpi_mem_valid(a);
                        if (dpi_mem_valid(a)) dpi_mem_write(a, d, {4'd0, s});
                        lat      = next_latency();
                        wcnt_q   <= lat;
                        aw_got_q <= 1'b0;
                        w_got_q  <= 1'b0;
                        wstate_q <= (lat == 0) ? W_RESP : W_WAIT;
                    end
                end
                W_WAIT: begin
                    if (wcnt_q <= 1) wstate_q <= W_RESP;
                    wcnt_q <= wcnt_q - 1;
                end
                W_RESP: if (s_bready) wstate_q <= W_IDLE;
                default: wstate_q <= W_IDLE;
            endcase
        end
    end

endmodule
