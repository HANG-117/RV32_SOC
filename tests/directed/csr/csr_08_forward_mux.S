#include "platform.h"

.option norvc
.option norelax
.section .text.init
.globl _start

_start:
    # Test 1: 相邻 ALU 前递
    addi t0, x0, 5
    addi t1, t0, 7
    add  t2, t1, t0
    addi t3, x0, 17
    bne  t2, t3, fail_1

    # Test 2: 隔一条指令前递
    addi s0, x0, 11
    addi s1, x0, 1
    add  s2, s0, s1
    addi s3, x0, 12
    bne  s2, s3, fail_2

    # Test 3: store 数据前递
    la   t4, data_area
    li   t5, 0x12345678
    sw   t5, 0(t4)
    lw   t6, 0(t4)
    bne  t6, t5, fail_3

    # Test 4: load-use 暂停与前递
    lw   a1, 0(t4)
    addi a2, a1, 1
    li   a3, 0x12345679
    bne  a2, a3, fail_4

    # Test 5: 分支比较前递
    addi a4, x0, 9
    addi a5, a4, 0
    beq  a5, a4, branch_ok
    j    fail_5

branch_ok:
    # Test 6: CSR rs1 前递
    li   a6, 0x5a5
    csrw mscratch, a6
    csrr a7, mscratch
    bne  a7, a6, fail_6

    # Test 7: MUL 结果前递
    addi s4, x0, 3
    addi s5, x0, 4
    mul  s6, s4, s5
    addi s7, s6, 1
    addi s8, x0, 13
    bne  s7, s8, fail_7

    # Test 8: JAL 链接寄存器写回与前递
    jal  ra, jal_target
jal_target:
    beq  ra, x0, fail_8

pass:
    li   a0, 0
    j    exit_sim
fail_1:
    li   a0, 1
    j    exit_sim
fail_2:
    li   a0, 2
    j    exit_sim
fail_3:
    li   a0, 3
    j    exit_sim
fail_4:
    li   a0, 4
    j    exit_sim
fail_5:
    li   a0, 5
    j    exit_sim
fail_6:
    li   a0, 6
    j    exit_sim
fail_7:
    li   a0, 7
    j    exit_sim
fail_8:
    li   a0, 8

exit_sim:
    li   t0, SIMCTRL_EXIT
    sw   a0, 0(t0)
1:  j    1b

.section .bss
.align 4
data_area:
    .word 0
