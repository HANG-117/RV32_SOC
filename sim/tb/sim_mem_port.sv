// =============================================================================
// sim_mem_port —— 统一内存的一个访问端口（仿真模型，已不再实例化）
// =============================================================================
// 接入 AXI4-Lite 后由 sim/tb/axi_lite_ram.sv 取代，sim_top 不再使用本模块。
// 保留它是为了留一份 bus_pkg 直连内存的参考实现，方便以后做旁路对比或调试。
//
// 存储放在 C++ 侧（sim/csrc/memory.cpp），通过 DPI 读写，所以多个端口看到的
// 是同一块内存。
//
// 延迟：请求握手后等待 latency 个周期再给响应（latency=0 时下一拍响应）。
//   +mem_latency=N        固定延迟 N
//   +mem_latency_rand=N   在 [0, N] 之间随机延迟（用来测流水线 stall）
// =============================================================================
module sim_mem_port
    import bus_pkg::*;
(
    input  logic     clk,
    input  logic     rst,

    input  logic     req_valid,
    output logic     req_ready,
    input  bus_req_t req,
    output logic     rsp_valid,
    input  logic     rsp_ready,
    output bus_rsp_t rsp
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

    typedef enum logic [1:0] { S_IDLE, S_WAIT, S_RESP } state_e;

    state_e      state_q;
    int unsigned cnt_q;
    bus_rsp_t    rsp_q;

    wire req_fire = req_valid && req_ready;

    function automatic int unsigned next_latency();
        if (rand_lat != 0) return $urandom_range(rand_lat, 0);
        return fixed_lat;
    endfunction

    assign req_ready = (state_q == S_IDLE);
    assign rsp_valid = (state_q == S_RESP);
    assign rsp       = rsp_q;

    always_ff @(posedge clk) begin
        int unsigned lat;
        if (rst) begin
            state_q <= S_IDLE;
            cnt_q   <= 0;
            rsp_q   <= '0;
        end else begin
            unique case (state_q)
                S_IDLE: if (req_fire) begin
                    // 在接收请求时完成读写，响应只是延后返回
                    if (!dpi_mem_valid(req.addr)) begin
                        rsp_q <= '{rdata: '0, err: 1'b1};
                    end else if (req.we) begin
                        dpi_mem_write(req.addr, req.wdata, {4'd0, req.wstrb});
                        rsp_q <= '{rdata: '0, err: 1'b0};
                    end else begin
                        rsp_q <= '{rdata: dpi_mem_read(req.addr), err: 1'b0};
                    end
                    lat = next_latency();
                    cnt_q   <= lat;
                    state_q <= (lat == 0) ? S_RESP : S_WAIT;
                end
                S_WAIT: begin
                    if (cnt_q <= 1) state_q <= S_RESP;
                    cnt_q <= cnt_q - 1;
                end
                S_RESP: if (rsp_ready) state_q <= S_IDLE;
                default: state_q <= S_IDLE;
            endcase
        end
    end

endmodule
