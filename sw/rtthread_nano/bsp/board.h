#ifndef RV32_SOC_RTT_BOARD_H
#define RV32_SOC_RTT_BOARD_H

#include <rtthread.h>
#include "platform.h"

/* 仿真中 CLINT mtime 每周期 +1，按 10 MHz 等效时钟配置 1 kHz OS Tick（每 Tick = 10,000 周期） */
#define SOC_TIME_FREQ_HZ  10000000UL

int  rt_hw_tick_init(void);
void rt_hw_us_delay(rt_uint32_t us);
void soc_board_fault(rt_uint32_t mcause, rt_uint32_t mepc);
__attribute__((noreturn)) void soc_sim_exit(rt_uint32_t code);

#endif
