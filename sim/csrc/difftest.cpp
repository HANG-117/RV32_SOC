// =============================================================================
// difftest.cpp —— Spike (libriscv) 指令级差分测试
// =============================================================================
// 每当 RTL 提交一条指令，与 Spike 核对：
//   1. PC 是否一致
//   2. 取到的 32 位指令字是否与内存一致
//   3. 通用寄存器写回值是否一致（计数器 CSR 与外设 MMIO 读自动同步到 Spike）
// =============================================================================
#include "sim.h"

#include <cinttypes>
#include <cstdio>
#include <cstring>
#include <deque>
#include <memory>
#include <optional>
#include <stdexcept>
#include <utility>
#include <vector>

#ifdef ENABLE_SPIKE
#include <riscv/abstract_device.h>
#include <riscv/devices.h>
#include <riscv/mmu.h>
#include <riscv/processor.h>
#include <riscv/sim.h>
#endif

namespace sim {

#ifdef ENABLE_SPIKE

namespace {

// UART + SIMCTRL 的 Spike 侧占位外设，避免 Spike 访存触发 Access Fault
class SimMmioDevice : public abstract_device_t {
public:
    bool load_seen = false;

    bool load(reg_t, size_t len, uint8_t* bytes) override {
        std::memset(bytes, 0, len);
        load_seen = true;
        return true;
    }
    bool store(reg_t, size_t, const uint8_t*) override {
        return true;
    }
    reg_t size() override { return MMIO_IO_SIZE; }
};

struct CommitRec {
    uint64_t id;
    uint64_t cycle;
    uint32_t rtl_pc;
    uint32_t spike_pc;
    uint32_t inst;
    bool     rd_we;
    uint8_t  rd;
    uint32_t rtl_wdata;
    uint32_t spike_wdata;
};

constexpr size_t            HISTORY_MAX = 32;
cfg_t                       g_cfg;
std::unique_ptr<sim_t>      g_spike;
processor_t*                g_proc = nullptr;
std::shared_ptr<SimMmioDevice> g_mmio;
std::deque<CommitRec>       g_hist;
uint64_t                    g_commit_id = 0;

bool is_counter_csr_read(uint32_t inst) {
    if ((inst & 0x7fu) != 0x73u || ((inst >> 12) & 0x7u) == 0u) return false;
    uint32_t csr = (inst >> 20) & 0xfffu;
    return csr == 0xb00u || csr == 0xb80u ||  // mcycle / mcycleh
           csr == 0xb02u || csr == 0xb82u ||  // minstret / minstreth
           csr == 0xc00u || csr == 0xc80u ||  // cycle / cycleh
           csr == 0xc01u || csr == 0xc81u ||  // time / timeh
           csr == 0xc02u || csr == 0xc82u;    // instret / instreth
}

bool is_clint_load(uint32_t inst, uint32_t rs1_val) {
    if ((inst & 0x7fu) != 0x03u) return false;
    int32_t imm = static_cast<int32_t>(inst) >> 20;
    uint32_t addr = rs1_val + static_cast<uint32_t>(imm);
    return addr >= CLINT_BASE && addr < (CLINT_BASE + CLINT_SIZE);
}

void dump_history_and_reason(const char* reason) {
    std::fprintf(stderr, "\n[difftest] MISMATCH: %s\n", reason);
    std::fprintf(stderr, "[difftest] recent commits (oldest -> newest):\n");
    for (const auto& r : g_hist) {
        std::fprintf(stderr,
                     "  #%-6" PRIu64 " cyc=%-8" PRIu64 " rtl_pc=0x%08x spike_pc=0x%08x inst=0x%08x",
                     r.id, r.cycle, r.rtl_pc, r.spike_pc, r.inst);
        if (r.rd_we && r.rd != 0) {
            std::fprintf(stderr, " x%-2u rtl=0x%08x spike=0x%08x",
                         r.rd, r.rtl_wdata, r.spike_wdata);
        }
        std::fputc('\n', stderr);
    }
}

}  // namespace

bool difftest_compiled_in() { return true; }

void difftest_init(const std::string& elf_path) {
    g_cfg = cfg_t();
    g_cfg.isa = "rv32im_zicsr";
    g_cfg.priv = "MSU";
    g_cfg.start_pc.set_global(RAM_BASE);
    g_cfg.mem_layout.push_back(mem_cfg_t(RAM_BASE, RAM_SIZE));

    std::vector<std::pair<reg_t, abstract_mem_t*>> mems;
    mems.push_back(std::make_pair(reg_t(RAM_BASE), new mem_t(RAM_SIZE)));

    std::vector<device_factory_sargs_t> plugin_factories;
    debug_module_config_t dm_config;
    std::vector<std::string> args{elf_path};

    g_spike = std::make_unique<sim_t>(
        &g_cfg, false, mems, plugin_factories, false,
        args, dm_config, nullptr, false, nullptr,
        false, nullptr, std::nullopt
    );

    g_mmio = std::make_shared<SimMmioDevice>();
    g_spike->add_device(UART_BASE, g_mmio);
    g_spike->start();
    g_proc = g_spike->get_core(0);
    g_hist.clear();
    g_commit_id = 0;
}

bool difftest_step(uint64_t cycle,
                   uint32_t pc,
                   uint32_t inst,
                   bool     rd_we,
                   uint8_t  rd,
                   uint32_t rd_wdata) {
    if (!g_proc) return false;

    uint32_t spike_pc = static_cast<uint32_t>(g_proc->get_state()->pc);
    uint32_t rs1      = (inst >> 15) & 0x1fu;
    uint32_t rs1_pre  = static_cast<uint32_t>(g_proc->get_state()->XPR[rs1]);

    CommitRec rec{g_commit_id++, cycle, pc, spike_pc, inst, rd_we, rd, rd_wdata, 0};

    if (pc != spike_pc) {
        g_hist.push_back(rec);
        char msg[128];
        std::snprintf(msg, sizeof(msg), "PC mismatch (RTL=0x%08x, Spike=0x%08x)", pc, spike_pc);
        dump_history_and_reason(msg);
        return false;
    }

    if (mem_in_range(pc, 4)) {
        uint32_t mem_inst = mem_read_word(pc);
        if (inst != mem_inst) {
            g_hist.push_back(rec);
            char msg[128];
            std::snprintf(msg, sizeof(msg),
                          "Instruction mismatch at 0x%08x (RTL=0x%08x, RAM=0x%08x)",
                          pc, inst, mem_inst);
            dump_history_and_reason(msg);
            return false;
        }
    }

    g_mmio->load_seen = false;
    g_proc->step(1);

    if (rd_we && rd != 0) {
        bool sync_nondet = is_counter_csr_read(inst) ||
                           g_mmio->load_seen ||
                           is_clint_load(inst, rs1_pre);
        if (sync_nondet) {
            g_proc->get_state()->XPR.write(rd, static_cast<reg_t>(int32_t(rd_wdata)));
        }
        uint32_t spike_wdata = static_cast<uint32_t>(g_proc->get_state()->XPR[rd]);
        rec.spike_wdata = spike_wdata;

        if (rd_wdata != spike_wdata) {
            g_hist.push_back(rec);
            char msg[128];
            std::snprintf(msg, sizeof(msg),
                          "x%u writeback mismatch at PC 0x%08x (RTL=0x%08x, Spike=0x%08x)",
                          rd, pc, rd_wdata, spike_wdata);
            dump_history_and_reason(msg);
            return false;
        }
    }

    g_hist.push_back(rec);
    if (g_hist.size() > HISTORY_MAX) g_hist.pop_front();
    return true;
}

void difftest_shutdown() {
    g_proc = nullptr;
    g_mmio.reset();
    g_spike.reset();
}

#else

bool difftest_compiled_in() { return false; }
void difftest_init(const std::string&) {
    throw std::runtime_error("simulator built without Spike support (ENABLE_SPIKE=0)");
}
bool difftest_step(uint64_t, uint32_t, uint32_t, bool, uint8_t, uint32_t) { return true; }
void difftest_shutdown() {}

#endif

}  // namespace sim
