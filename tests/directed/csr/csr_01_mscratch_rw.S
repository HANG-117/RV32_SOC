#include "platform.h"

.option norvc
.section .text.init
.globl _start

_start:
    li   t0, 0x12345678
    csrw mscratch, t0
    csrr t1, mscratch
    bne  t0, t1, fail

pass:
    li   t0, SIMCTRL_EXIT
    sw   zero, 0(t0)
1:  j    1b

fail:
    li   t0, SIMCTRL_EXIT
    li   t1, 0xE1
    sw   t1, 0(t0)
1:  j    1b
