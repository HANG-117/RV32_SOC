#include "platform.h"

.option norvc
.section .text.init
.globl _start

_start:
    csrw mscratch, zero
    csrr t0, mscratch
    bnez t0, fail1

    li   t1, 0x0f
    csrs mscratch, t1
    csrr t2, mscratch
    li   t3, 0x0f
    bne  t2, t3, fail2

    li   t1, 0x03
    csrc mscratch, t1
    csrr t2, mscratch
    li   t3, 0x0c
    bne  t2, t3, fail3

    csrwi mscratch, 31
    csrr  t2, mscratch
    li    t3, 31
    bne   t2, t3, fail4

    csrci mscratch, 1
    csrr  t2, mscratch
    li    t3, 30
    bne   t2, t3, fail5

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
    j    exit_sim
fail4:
    li   a0, 0xE4
    j    exit_sim
fail5:
    li   a0, 0xE5

exit_sim:
    li   t0, SIMCTRL_EXIT
    sw   a0, 0(t0)
1:  j    1b
