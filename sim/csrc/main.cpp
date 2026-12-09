// =============================================================================
// rv32_soc 仿真主程序
// =============================================================================
// 用法：build/sim/Vsim_top +elf=<file.elf> [选项]
//   +elf=PATH             要运行的程序（必填）
//   +max_cycles=N         最大仿真周期，默认 10,000,000，0 表示不限制
//   +mem_latency=N        内存固定延迟（由 SV 侧读取）
//   +mem_latency_rand=N   内存随机延迟 [0, N]（由 SV 侧读取）
//   +interactive          UART 接收终端输入（RT-Thread MSH）
//   +commit_log           打印每条提交指令
//   +trace=PATH           输出 VCD 波形（需要以 TRACE=1 编译）
//
// 退出码：0 = PASS，1 = 程序报告 FAIL，2 = 超时，3 = 仿真环境错误
// TODO(迁移第 2 步)：接入 Spike 差分测试（difftest.cpp），比较 commit_* 信号。
// =============================================================================
#include <cinttypes>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>

#include "Vsim_top.h"
#include "sim.h"
#include "svdpi.h"
#include "verilated.h"
#if VM_TRACE
#include "verilated_vcd_c.h"
#endif

namespace sim {
ExitState& exit_state() {
    static ExitState s;
    return s;
}
}  // namespace sim

extern "C" void dpi_sim_exit(unsigned int code) {
    auto& s = sim::exit_state();
    if (!s.requested) {
        s.requested = true;
        s.code      = code;
    }
}

// 注意：commandArgsPlusMatch 返回的是内部缓冲区，必须马上拷贝
static bool plusarg(const char* name, std::string* value = nullptr) {
    std::string v = Verilated::commandArgsPlusMatch(name);
    size_t n = std::strlen(name);
    if (v.size() < n + 1 || v[0] != '+' || v.compare(1, n, name) != 0) return false;
    if (value) *value = v.substr(1 + n);
    return true;
}

int main(int argc, char** argv) {
    auto ctx = std::make_unique<VerilatedContext>();
    ctx->commandArgs(argc, argv);
    Verilated::commandArgs(argc, argv);

    std::string elf_path, mc, trace_path;
    if (!plusarg("elf=", &elf_path)) {
        std::fprintf(stderr, "usage: %s +elf=<file.elf> [+max_cycles=N] ...\n", argv[0]);
        return 3;
    }
    uint64_t max_cycles  = plusarg("max_cycles=", &mc) ? std::strtoull(mc.c_str(), nullptr, 0)
                                                       : 10'000'000ull;
    bool commit_log      = plusarg("commit_log");
    bool interactive     = plusarg("interactive");

    try {
        sim::mem_init();
        uint32_t entry = sim::load_elf(elf_path);
        std::fprintf(stderr, "[sim] loaded %s, entry=0x%08x\n", elf_path.c_str(), entry);
    } catch (const std::exception& e) {
        std::fprintf(stderr, "[sim] error: %s\n", e.what());
        return 3;
    }
    sim::uart_init(interactive);

    auto top = std::make_unique<Vsim_top>(ctx.get());

#if VM_TRACE
    std::unique_ptr<VerilatedVcdC> vcd;
    if (plusarg("trace=", &trace_path)) {
        ctx->traceEverOn(true);
        vcd = std::make_unique<VerilatedVcdC>();
        top->trace(vcd.get(), 99);
        vcd->open(trace_path.c_str());
    }
#endif

    auto tick = [&]() {
        top->clk = 0;
        top->eval();
        ctx->timeInc(1);
#if VM_TRACE
        if (vcd) vcd->dump(ctx->time());
#endif
        top->clk = 1;
        top->eval();
        ctx->timeInc(1);
#if VM_TRACE
        if (vcd) vcd->dump(ctx->time());
#endif
    };

    // 复位 10 个周期
    top->rst = 1;
    for (int i = 0; i < 10; i++) tick();
    top->rst = 0;

    uint64_t cycles = 0, commits = 0;
    auto& ex = sim::exit_state();

    while (!ex.requested && !ctx->gotFinish() && (max_cycles == 0 || cycles < max_cycles)) {
        tick();
        cycles++;
        if (top->commit_valid) {
            commits++;
            if (commit_log) {
                std::fprintf(stderr, "[commit] pc=0x%08x inst=0x%08x", top->commit_pc, top->commit_inst);
                if (top->commit_rd_we && top->commit_rd)
                    std::fprintf(stderr, " x%-2u=0x%08x", top->commit_rd, top->commit_rd_wdata);
                std::fputc('\n', stderr);
            }
        }
        if ((cycles & 0x3ff) == 0) sim::uart_poll_stdin();
    }

    top->final();
#if VM_TRACE
    if (vcd) vcd->close();
#endif
    sim::uart_shutdown();

    int ret;
    if (ex.requested) {
        ret = ex.code == 0 ? 0 : 1;
        std::fprintf(stderr, "[sim] %s (exit code %u)", ret == 0 ? "PASS" : "FAIL", ex.code);
    } else {
        ret = 2;
        std::fprintf(stderr, "[sim] TIMEOUT");
    }
    std::fprintf(stderr, ", cycles=%" PRIu64 ", instret=%" PRIu64, cycles, commits);
    if (commits) std::fprintf(stderr, ", IPC=%.3f", (double)commits / (double)cycles);
    std::fputc('\n', stderr);
    return ret;
}
