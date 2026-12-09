#include <rtthread.h>
#include "board.h"

__attribute__((noreturn)) void soc_sim_exit(rt_uint32_t code) {
    REG32(SIMCTRL_EXIT) = code;
    while (1) { }
}

void soc_board_fault(rt_uint32_t mcause, rt_uint32_t mepc) {
    rt_uint32_t mtval;
    __asm__ volatile ("csrr %0, mtval" : "=r"(mtval));

    rt_kprintf("\n[CPU FAULT] mcause=0x%08x mepc=0x%08x mtval=0x%08x\n",
               mcause, mepc, mtval);
    soc_sim_exit(0x100u | (mcause & 0xffu));
}

void rt_hw_us_delay(rt_uint32_t us) {
    rt_uint32_t ticks = us * (SOC_TIME_FREQ_HZ / 1000000UL);
    rt_uint32_t start = REG32(CLINT_MTIME_LO);
    while ((REG32(CLINT_MTIME_LO) - start) < ticks) { }
}

void rt_hw_board_init(void) {
    rt_hw_tick_init();

#ifdef RT_USING_HEAP
    extern char __heap_start__;
    extern char __heap_end__;
    rt_system_heap_init((void *)&__heap_start__, (void *)&__heap_end__);
#endif

#ifdef RT_USING_COMPONENTS_INIT
    rt_components_board_init();
#endif
}
