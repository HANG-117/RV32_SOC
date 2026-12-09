// 仿真全局状态和各模块接口
#pragma once
#include <cstdint>
#include <string>

namespace sim {

// ---------------------------------------------------------------- 退出状态
struct ExitState {
    bool     requested = false;
    uint32_t code      = 0;
};
ExitState& exit_state();

// ---------------------------------------------------------------- 内存与外设地址
constexpr uint32_t RAM_BASE     = 0x80000000u;
constexpr uint32_t RAM_SIZE     = 0x10000000u;   // 256 MB，和 rtl/pkg/soc_pkg.sv 保持一致
constexpr uint32_t CLINT_BASE   = 0x02000000u;
constexpr uint32_t CLINT_SIZE   = 0x00010000u;
constexpr uint32_t UART_BASE    = 0x10000000u;
constexpr uint32_t MMIO_IO_SIZE = 0x00002000u;   // UART (4KB) + SIMCTRL (4KB)

void     mem_init();
bool     mem_in_range(uint32_t addr, uint32_t len = 1);
uint8_t* mem_ptr(uint32_t addr);
uint32_t mem_read_word(uint32_t addr);
uint32_t load_elf(const std::string& path);

// ---------------------------------------------------------------- UART
void uart_init(bool interactive, const std::string& inject_cmd = "");
void uart_poll_stdin();
void uart_shutdown();

// ---------------------------------------------------------------- Spike 差分测试
bool difftest_compiled_in();
void difftest_init(const std::string& elf_path);
// 返回 true 表示比对一致；返回 false 表示发现失配（已打印最近提交历史）
bool difftest_step(uint64_t cycle,
                   uint32_t pc,
                   uint32_t inst,
                   bool     rd_we,
                   uint8_t  rd,
                   uint32_t rd_wdata);
void difftest_shutdown();

}  // namespace sim
