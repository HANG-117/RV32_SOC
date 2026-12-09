#include "platform.h"

.option norvc
.option norelax
.section .text.init
.globl _start

_start:
    la   t0, trap_entry
    csrw mtvec, t0
    li   s0, 0

    # 非法 CSR（0x7c0），应触发 illegal instruction trap 且 mtval 为指令编码
    .word 0x7c0022f3

after_illegal:
    li   t0, 1
    bne  s0, t0, fail1
    j    pass

    .align 2
trap_entry:
    csrr t0, mcause
    li   t1, 2
    bne  t0, t1, fail2

    csrr t0, mtval
    li   t1, 0x7c0022f3
    bne  t0, t1, fail3

    li   s0, 1
    csrr t0, mepc
    addi t0, t0, 4
    csrw mepc, t0
    mret

pass:
    li   a0, 0
    j    exit_sim
fail1:
    li   a0, 0xE1
    j    exit_sim
fail2:
    li   a0, 0xE2
    j    exit_sim
fail3:
    li   a0, 0xE3

exit_sim:
    li   t0, SIMCTRL_EXIT
    sw   a0, 0(t0)
1:  j    1b
