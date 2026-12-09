/* 仿真 SoC 地址映射（和 rtl/pkg/soc_pkg.sv 保持一致） */
#ifndef PLATFORM_H
#define PLATFORM_H

#ifndef __ASSEMBLER__
#include <stdint.h>
#define REG32(addr)          (*(volatile uint32_t *)(uintptr_t)(addr))
#endif

/* 统一内存 */
#define RAM_BASE             0x80000000
#define RAM_SIZE             0x10000000   /* 256 MB */

/* CLINT */
#define CLINT_BASE           0x02000000
#define CLINT_MSIP           (CLINT_BASE + 0x0000)
#define CLINT_MTIMECMP_LO    (CLINT_BASE + 0x4000)
#define CLINT_MTIMECMP_HI    (CLINT_BASE + 0x4004)
#define CLINT_MTIME_LO       (CLINT_BASE + 0xBFF8)
#define CLINT_MTIME_HI       (CLINT_BASE + 0xBFFC)

/* UART */
#define UART_BASE            0x10000000
#define UART_TXDATA          (UART_BASE + 0x0)
#define UART_RXDATA          (UART_BASE + 0x4)
#define UART_STATUS          (UART_BASE + 0x8)
#define UART_STATUS_RX_VALID (1 << 0)
#define UART_STATUS_TX_BUSY  (1 << 1)

/* 仿真控制 */
#define SIMCTRL_BASE         0x10001000
#define SIMCTRL_EXIT         (SIMCTRL_BASE + 0x0)

#endif
