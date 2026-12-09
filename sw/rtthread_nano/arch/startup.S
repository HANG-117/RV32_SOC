#include "cpuport.h"

    .section .text.init, "ax"
    .align 2
    .global _start
    .type _start, @function

_start:
    csrw mstatus, zero
    csrw mie, zero

    la sp, __stack_top__
    .option push
    .option norelax
    la gp, __global_pointer$
    .option pop

    la t0, trap_entry
    csrw mtvec, t0

    /* Initialized data normally arrives in the DRAM image.  Keep the copy
       path for link layouts with a separate load address, but skip it when
       load and run addresses are identical. */
    la a0, __data_load_start__
    la a1, __data_start__
    la a2, __data_end__
    beq a0, a1, .Lclear_bss
    beq a1, a2, .Lclear_bss

.Lcopy_data:
    LOAD t0, 0(a0)
    STORE t0, 0(a1)
    addi a0, a0, REGBYTES
    addi a1, a1, REGBYTES
    bltu a1, a2, .Lcopy_data

.Lclear_bss:
    la a0, __bss_start__
    la a1, __bss_end__
    beq a0, a1, .Lcall_startup

.Lclear_bss_loop:
    STORE zero, 0(a0)
    addi a0, a0, REGBYTES
    bltu a0, a1, .Lclear_bss_loop

.Lcall_startup:
    call rtthread_startup

.Lhang:
    j .Lhang

    .size _start, . - _start
