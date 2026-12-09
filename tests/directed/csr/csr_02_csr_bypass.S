#include "platform.h"

.option norvc
.section .text.init
.globl _start

_start:
    li   t0, 0x55aa55aa
    csrw mscratch, t0
    csrr t1, mscratch
    bne  t1, t0, fail1

    li   t2, 0x0000000f
    csrw mscratch, t2
    csrr t3, mscratch
    addi t4, t3, 1
    li   t5, 0x00000010
    bne  t4, t5, fail2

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
