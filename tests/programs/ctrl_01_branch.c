// ==============================================================================
// test_branch.c - 分支预测与跳转极限测试
// 测试重点：BEQ/BNE/BLT/BGE/BLTU/BGEU 所有条件分支、
//          JAL/JALR 无条件跳转、分支预测器压力 (BTB 查表 + EX 验证)、
//          循环展开、密集的条件嵌套、Pattern 分支 (交替/随机)
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// ==========================================
// 1. 所有条件分支全覆盖
// ==========================================
int test_all_branches() {
    volatile int32_t a = 10, b = 20, c = 10;
    volatile uint32_t ua = 0x80000000, ub = 0x7FFFFFFF;

    // BEQ
    if (a == c) { /* 应该走 */ } else { return 0; }
    if (a == b) { return 0; } /* 不应该走 */

    // BNE
    if (a != b) { /* 应该走 */ } else { return 0; }
    if (a != c) { return 0; } /* 不应该走 */

    // BLT (有符号小于)
    if (a < b) { /* 应该走 */ } else { return 0; }
    if (b < a) { return 0; } /* 不应该走 */

    // BGE (有符号大于等于)
    if (b >= a) { /* 应该走 */ } else { return 0; }
    if (a >= b) { return 0; } /* 不应该走 */
    if (a >= c) { /* 应该走 (等于) */ } else { return 0; }

    // BLTU (无符号小于)
    // 0x80000000 (无符号大) < 0x7FFFFFFF (无符号小)? 不，0x80000000 > 0x7FFFFFFF
    if (ua < ub) { return 0; } /* 不应该走: 0x80000000 无符号大于 0x7FFFFFFF */
    if (ub < ua) { /* 应该走 */ } else { return 0; }

    // BGEU (无符号大于等于)
    if (ua >= ub) { /* 应该走 */ } else { return 0; }

    return 1;
}

// ==========================================
// 2. JAL/JALR 跳转测试
// ==========================================
int test_jumps() {
    volatile int result = 0;

    // JAL 前向跳转
    __asm__ volatile (
        "jal x0, 1f\n\t"
        "addi %0, %0, 999\n\t"  // 不应该执行
        "1:\n\t"
        "addi %0, %0, 1\n\t"
        : "+r"(result)
    );
    if (result != 1) return 0;

    // JAL 后向跳转 (循环)
    volatile int count = 0;
    __asm__ volatile (
        "li %0, 10\n\t"
        "1:\n\t"
        "addi %0, %0, -1\n\t"
        "bnez %0, 1b\n\t"
        : "+r"(count)
    );
    if (count != 0) return 0;

    // JALR 通过寄存器间接跳转
    volatile int target = 0;
    void* func_ptr;
    __asm__ volatile (
        "la %0, 2f\n\t"
        : "=r"(func_ptr)
    );
    __asm__ volatile (
        "addi %0, %0, 1\n\t"
        "jalr x0, %1, 0\n\t"
        "addi %0, %0, 999\n\t"  // 不应该执行
        "2:\n\t"
        "addi %0, %0, 2\n\t"
        : "+r"(target)
        : "r"(func_ptr)
    );
    if (target != 3) return 0;

    return 1;
}

// ==========================================
// 3. Pattern 分支预测压力 (交替模式)
// 让 BTB 不断预测错误，测试 Flush 逻辑
// ==========================================
int test_pattern_branch() {
    volatile int sum = 0;

    // 交替模式：奇偶交替，让简单预测器反复失败
    for (int i = 0; i < 100; i++) {
        if (i & 1) {
            sum += i * 2;
        } else {
            sum -= i;
        }
    }

    // 计算期望值:
    // 偶数 (i=0,2,...,98): sum -= i  => 减去 0+2+...+98 = 2450
    // 奇数 (i=1,3,...,99): sum += i*2 => 加上 2*(1+3+...+99) = 2*2500 = 5000
    // 总和 = 5000 - 2450 = 2550
    if (sum != 2550) return 0;

    return 1;
}

// ==========================================
// 4. 深度嵌套分支
// ==========================================
int test_nested_branch() {
    volatile int a = 15, b = 20, c = 25, d = 30;
    volatile int path = 0;

    if (a < b) {
        if (b < c) {
            if (c < d) {
                if (a + b == 35) {
                    if (c - b == 5) {
                        path = 6;  // 走到这里
                    } else {
                        path = 5;
                    }
                } else {
                    path = 4;
                }
            } else {
                path = 3;
            }
        } else {
            path = 2;
        }
    } else {
        path = 1;
    }

    if (path != 6) return 0;

    // 多路分支 (模拟 switch-case)
    volatile int x = 3;
    volatile int result = 0;

    if (x == 1)      result = 10;
    else if (x == 2) result = 20;
    else if (x == 3) result = 30;
    else if (x == 4) result = 40;
    else             result = 50;

    if (result != 30) return 0;

    return 1;
}

// ==========================================
// 5. 循环边界测试
// ==========================================
int test_loop_edges() {
    volatile int sum = 0;

    // 循环 0 次
    for (int i = 0; i < 0; i++) sum += i;
    if (sum != 0) return 0;

    // 循环 1 次
    for (int i = 0; i < 1; i++) sum += i;
    if (sum != 0) return 0;

    // 循环 256 次 (2的幂，边界)
    sum = 0;
    for (int i = 0; i < 256; i++) sum += i;
    // 0+1+...+255 = 255*256/2 = 32640
    if (sum != 32640) return 0;

    // 递减循环
    sum = 0;
    for (int i = 100; i > 0; i--) sum += i;
    // 1+2+...+100 = 5050
    if (sum != 5050) return 0;

    // while 循环
    sum = 0;
    int j = 0;
    while (j < 50) {
        sum += j;
        j++;
    }
    // 0+1+...+49 = 1225
    if (sum != 1225) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_all_branches())   passed = 0;
    if (!test_jumps())          passed = 0;
    if (!test_pattern_branch()) passed = 0;
    if (!test_nested_branch())  passed = 0;
    if (!test_loop_edges())     passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
