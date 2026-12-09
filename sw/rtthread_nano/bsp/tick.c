#include <rthw.h>
#include <rtthread.h>
#include "board.h"

#define MIE_MSIE         (1u << 3)
#define MIE_MTIE         (1u << 7)
#define MCAUSE_INTERRUPT 0x80000000u
#define MCAUSE_CODE_MASK 0x7fffffffu
#define IRQ_M_SOFT       3u
#define IRQ_M_TIMER      7u

static rt_uint64_t tick_cycles;
volatile rt_uint32_t g_rtthread_irq_ticks;

static rt_uint64_t clint_mtime_read(void) {
    rt_uint32_t hi0, lo, hi1;
    do {
        hi0 = REG32(CLINT_MTIME_HI);
        lo  = REG32(CLINT_MTIME_LO);
        hi1 = REG32(CLINT_MTIME_HI);
    } while (hi0 != hi1);
    return ((rt_uint64_t)hi1 << 32) | lo;
}

static void clint_mtimecmp_write(rt_uint64_t value) {
    REG32(CLINT_MTIMECMP_HI) = 0xffffffffu;
    REG32(CLINT_MTIMECMP_LO) = (rt_uint32_t)value;
    REG32(CLINT_MTIMECMP_HI) = (rt_uint32_t)(value >> 32);
}

int rt_hw_tick_init(void) {
    rt_uint32_t mie_mask = MIE_MTIE | MIE_MSIE;
    __asm__ volatile ("csrc mie, %0" :: "r"(mie_mask) : "memory");
    REG32(CLINT_MSIP) = 0;

    tick_cycles = (rt_uint64_t)SOC_TIME_FREQ_HZ / RT_TICK_PER_SECOND;
    if (tick_cycles == 0) tick_cycles = 1;

    clint_mtimecmp_write(clint_mtime_read() + tick_cycles);
    rt_uint32_t mtie = MIE_MTIE;
    __asm__ volatile ("csrs mie, %0" :: "r"(mtie) : "memory");
    return 0;
}

void handle_trap(rt_ubase_t mcause, rt_ubase_t mepc, rt_ubase_t *stack_frame) {
    (void)stack_frame;
    rt_ubase_t cause = mcause & MCAUSE_CODE_MASK;

    if (mcause & MCAUSE_INTERRUPT) {
        if (cause == IRQ_M_TIMER) {
            g_rtthread_irq_ticks++;
            clint_mtimecmp_write(clint_mtime_read() + tick_cycles);
            rt_tick_increase();
            return;
        }
        if (cause == IRQ_M_SOFT) {
            REG32(CLINT_MSIP) = 0;
            return;
        }
    }

    soc_board_fault(mcause, mepc);
}
