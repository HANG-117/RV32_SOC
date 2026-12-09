#include "cpuport.h"

    .section .text.entry, "ax"
    .align 2
    .global trap_entry
    .type trap_entry, @function

trap_entry:
    addi sp, sp, -32 * REGBYTES

    STORE x1,   1 * REGBYTES(sp)

    csrr  x1, mstatus
    STORE x1,   2 * REGBYTES(sp)

    csrr  x1, mepc
    STORE x1,   0 * REGBYTES(sp)

    STORE x4,   4 * REGBYTES(sp)
    STORE x5,   5 * REGBYTES(sp)
    STORE x6,   6 * REGBYTES(sp)
    STORE x7,   7 * REGBYTES(sp)
    STORE x8,   8 * REGBYTES(sp)
    STORE x9,   9 * REGBYTES(sp)
    STORE x10, 10 * REGBYTES(sp)
    STORE x11, 11 * REGBYTES(sp)
    STORE x12, 12 * REGBYTES(sp)
    STORE x13, 13 * REGBYTES(sp)
    STORE x14, 14 * REGBYTES(sp)
    STORE x15, 15 * REGBYTES(sp)
    STORE x16, 16 * REGBYTES(sp)
    STORE x17, 17 * REGBYTES(sp)
    STORE x18, 18 * REGBYTES(sp)
    STORE x19, 19 * REGBYTES(sp)
    STORE x20, 20 * REGBYTES(sp)
    STORE x21, 21 * REGBYTES(sp)
    STORE x22, 22 * REGBYTES(sp)
    STORE x23, 23 * REGBYTES(sp)
    STORE x24, 24 * REGBYTES(sp)
    STORE x25, 25 * REGBYTES(sp)
    STORE x26, 26 * REGBYTES(sp)
    STORE x27, 27 * REGBYTES(sp)
    STORE x28, 28 * REGBYTES(sp)
    STORE x29, 29 * REGBYTES(sp)
    STORE x30, 30 * REGBYTES(sp)
    STORE x31, 31 * REGBYTES(sp)

    mv   s0, sp
    la   sp, __stack_top__

    call rt_interrupt_enter
    csrr a0, mcause
    csrr a1, mepc
    mv   a2, s0
    call handle_trap
    call rt_interrupt_leave

    mv   sp, s0

    la   s0, rt_thread_switch_interrupt_flag
    lw   s2, 0(s0)
    beqz s2, .Lrestore_context
    sw   zero, 0(s0)

    la   s0, rt_interrupt_from_thread
    LOAD s1, 0(s0)
    STORE sp, 0(s1)

    la   s0, rt_interrupt_to_thread
    LOAD s1, 0(s0)
    LOAD sp, 0(s1)

.Lrestore_context:
    j rt_hw_context_switch_exit

    .size trap_entry, . - trap_entry
