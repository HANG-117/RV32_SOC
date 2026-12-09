#include "platform.h"

.option norvc
.option norelax
.section .text.init
.globl _start

_start:
    la   t0, trap_entry
    csrw mtvec, t0
    li   s0, 0

    # 清零 mtime
    li   t0, CLINT_MTIME_LO
    sw   zero, 0(t0)
    sw   zero, 4(t0)

    # 设置 mtimecmp = 20（RV32 安全写序：先将高位写全 1）
    li   t0, CLINT_MTIMECMP_LO
    li   t1, -1
    sw   t1, 4(t0)
    li   t1, 20
    sw   t1, 0(t0)
    sw   zero, 4(t0)

    # 使能机器定时器中断 mie.MTIE (bit 7) 和全局中断 mstatus.MIE (bit 3)
    li   t0, 0x80
    csrw mie, t0
    li   t0, 0x8
    csrw mstatus, t0

    li   t6, 2000
wait_loop:
    bnez s0, pass
    addi t6, t6, -1
    bnez t6, wait_loop
    j    fail1

    .align 2
trap_entry:
    csrr t0, mcause
    li   t1, 0x80000007
    bne  t0, t1, fail2

    li   t0, CLINT_MTIMECMP_LO
    li   t1, -1
    sw   t1, 4(t0)
    sw   t1, 0(t0)

    li   t0, 0x80
    csrc mie, t0

    li   s0, 1
    mret

pass:
    li   a0, 0
    j    exit_sim
fail1:
    li   a0, 0xE1
    j    exit_sim
fail2:
    li   a0, 0xE2

exit_sim:
    li   t0, SIMCTRL_EXIT
    sw   a0, 0(t0)
1:  j    1b
