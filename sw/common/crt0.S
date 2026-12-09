/* 裸机启动代码：设置 gp/sp、清 bss、调用 main，main 的返回值作为退出码 */
#include "platform.h"

    .section .text.init
    .globl _start
_start:
    .option push
    .option norelax
    la      gp, __global_pointer$
    .option pop
    la      sp, __stack_top

    /* 未处理的异常直接以错误码退出 */
    la      t0, trap_entry
    csrw    mtvec, t0

    la      t0, __bss_start
    la      t1, __bss_end
1:  bgeu    t0, t1, 2f
    sw      zero, 0(t0)
    addi    t0, t0, 4
    j       1b
2:
    call    main

    .globl _exit
_exit:                          /* a0 = 退出码 */
    li      t0, SIMCTRL_EXIT
    sw      a0, 0(t0)
3:  j       3b

    .align 2
trap_entry:
    csrr    a0, mcause
    ori     a0, a0, 0x100       /* 退出码 0x1xx 表示意外异常，低位是 mcause */
    j       _exit
