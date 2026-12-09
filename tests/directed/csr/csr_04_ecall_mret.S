#include "platform.h"

.option norvc
.option norelax
.section .text.init
.globl _start

_start:
    la   t0, trap_entry
    csrw mtvec, t0
    li   s0, 0
    ecall
    li   t1, 1
    bne  s0, t1, fail1

pass:
    li   a0, 0
    j    exit_sim

    .align 2
trap_entry:
    csrr t0, mcause
    li   t1, 11
    bne  t0, t1, fail2

    csrr t0, mepc
    addi t0, t0, 4
    csrw mepc, t0

    li   s0, 1
    mret

fail1:
    li   a0, 0xE1
    j    exit_sim
fail2:
    li   a0, 0xE2

exit_sim:
    li   t0, SIMCTRL_EXIT
    sw   a0, 0(t0)
1:  j    1b
