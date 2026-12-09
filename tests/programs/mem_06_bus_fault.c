// ==============================================================================
// mem_06_bus_fault.c —— 总线错误 -> 访问异常
// ==============================================================================
// 覆盖 AXI4-Lite 的两条错误来源：
//   1. 外设窗口内没有外设的地址：bus_decoder 回 err，axi2bus 转成 SLVERR
//   2. 完全未映射的地址：互联默认从设备回 DECERR
// 读错误应转成 Load Access Fault（mcause=5），写错误转成 Store Access Fault
// （mcause=7），mtval 是出错地址；异常返回后 Cache 必须还能正常工作。
// ==============================================================================

#include <stdint.h>
#include "simlib.h"

volatile uint32_t fault_cause;
volatile uint32_t fault_tval;
volatile uint32_t fault_count;

static volatile uint32_t data[4] __attribute__((aligned(16)));

void trap_handle(void) __attribute__((interrupt("machine"), aligned(4)));

void trap_handle(void) {
    uint32_t cause, epc, tval;
    __asm__ volatile ("csrr %0, mcause" : "=r"(cause));
    __asm__ volatile ("csrr %0, mepc"   : "=r"(epc));
    __asm__ volatile ("csrr %0, mtval"  : "=r"(tval));
    fault_cause = cause;
    fault_tval  = tval;
    fault_count++;
    epc += 4;                       // 跳过出错的那条访存指令
    __asm__ volatile ("csrw mepc, %0" : : "r"(epc));
}

int main(void) {
    __asm__ volatile ("csrw mtvec, %0" : : "r"(trap_handle));

    // 1. 外设窗口内的空洞 -> SLVERR
    fault_count = 0;
    (void)REG32(0x00001000);
    CHECK(fault_count == 1);
    CHECK(fault_cause == 5);
    CHECK(fault_tval == 0x00001000u);

    // 2. 完全未映射的地址 -> DECERR
    (void)REG32(0x20000000);
    CHECK(fault_count == 2);
    CHECK(fault_cause == 5);
    CHECK(fault_tval == 0x20000000u);

    // 3. 写未映射地址 -> Store Access Fault
    REG32(0x20000000) = 0x12345678u;
    CHECK(fault_count == 3);
    CHECK(fault_cause == 7);
    CHECK(fault_tval == 0x20000000u);

    // 4. 出错之后 Cache 仍然正常：填充、写命中、再读
    for (uint32_t i = 0; i < 4; i++) data[i] = 0x1000u + i;
    for (uint32_t i = 0; i < 4; i++) CHECK(data[i] == 0x1000u + i);
    data[2] = 0xABCDu;
    CHECK(data[2] == 0xABCDu);
    CHECK(data[3] == 0x1003u);

    // 5. 再触发一次错误，确认异常通路没有被前面的填充卡住
    (void)REG32(0x20000004);
    CHECK(fault_count == 4);
    CHECK(fault_cause == 5);

    sim_puts("mem_06_bus_fault ok\n");
    return 0;
}
