#include "platform.h"

.option norvc
.option norelax
.section .text.init
.globl _start

_start:
    la   t0, trap_entry
    csrw mtvec, t0

    # ecall 前设置 mstatus.MIE = 1
    li   t0, 0x8
    csrw mstatus, t0

    ecall

    # mret 返回后 MIE 应恢复为 1
    csrr t1, mstatus
    andi t2, t1, 0x8
    beqz t2, fail1

pass:
    li   a0, 0
    j    exit_sim

    .align 2
trap_entry:
    # trap handler 内：MIE=0，MPIE=1
    csrr t0, mstatus
    andi t1, t0, 0x8
    bnez t1, fail2
    andi t1, t0, 0x80
    beqz t1, fail3

    csrr t0, mepc
    addi t0, t0, 4
    csrw mepc, t0
    mret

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
