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

// ---------------------------------------------------------------- 内存
constexpr uint32_t RAM_BASE = 0x80000000u;
constexpr uint32_t RAM_SIZE = 0x10000000u;   // 256 MB，和 rtl/pkg/soc_pkg.sv 保持一致

void     mem_init();
bool     mem_in_range(uint32_t addr, uint32_t len = 1);
uint8_t* mem_ptr(uint32_t addr);
// 加载 ELF32 的所有 PT_LOAD 段，返回入口地址；失败时抛出 std::runtime_error
uint32_t load_elf(const std::string& path);

// ---------------------------------------------------------------- UART
void uart_init(bool interactive);
void uart_poll_stdin();
void uart_shutdown();

}  // namespace sim
