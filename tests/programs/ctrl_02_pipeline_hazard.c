// ==============================================================================
// test_pipeline.c - 流水线与冒险逻辑极限测试
// 测试重点：前递(Forwarding), Load-Use Stall, 密集分支, 算术逻辑边界
// ==============================================================================

#include <stdint.h>

// 防止编译器优化掉我们的精心设计
#pragma GCC push_options
#pragma GCC optimize ("O0")

int test_pipeline_hazards() {
    volatile uint32_t a = 1, b = 2, c = 3, d = 4, e = 5;
    
    // 【修改点1】手动在堆栈(DRAM)中初始化数组，完美避开 IROM 的只读限制
    volatile uint32_t arr[5];
    arr[0] = 10;
    arr[1] = 20;
    arr[2] = 30;
    arr[3] = 40;
    arr[4] = 50;

    // 1. 极限前递测试 (ALU to ALU)
    // 连续依赖链，必须触发完美的前递
    a = b + c; // a = 5
    d = a * 2; // d = 10 (依赖上一步的 a)
    e = d - b; // e = 8  (依赖上一步的 d)

    if (e != 8) return 0;

    // 2. Load-Use 冒险测试 (MEM to ALU)
    // 内存读取后立刻使用，CPU 必须 Stall 一拍 (如果不是静态调度)
    volatile uint32_t *p = &arr[2];
    uint32_t val;
    __asm__ volatile (
        "lw %0, 0(%1)\n\t"  // val = arr[2] = 30
        "addi %0, %0, 5\n\t"// 紧接着使用 val，必须 stall！结果应为 35
        : "=r"(val)
        : "r"(p)
    );

    if (val != 35) return 0;

    // 3. 密集分支与循环控制测试
    // 测试分支预测器（如果有）或者 Flush 逻辑的鲁棒性
    uint32_t sum = 0;
    for (int i = 0; i < 100; i++) {
        if (i % 2 == 0) {
            sum += i; // 偶数相加
        } else {
            sum -= (i - 1); // 奇数减去上一个偶数
        }
        
        // 故意制造内部分支
        if (sum > 500) {
            sum = sum % 10; 
        }
    }
    // 【修改点2】经过 100 次循环 (i=0~99)，每次奇数步都会抵消偶数步的增量
    // 例如 i=98 时 sum 变成 98，i=99 时 sum 减去 98 归零。最终 sum 必须为 0！
    if (sum != 0) return 0;

    // 4. 算术边界测试
    // 有符号与无符号的边界情况
    int32_t neg = -1;
    uint32_t pos = 0xFFFFFFFF;
    if ((uint32_t)neg != pos) return 0; // 检查符号扩展

    int32_t min_int = 0x80000000;
    int32_t div_res = min_int / -1; 
    // 这是一个经典的 RISC-V 异常测试点，规范要求不触发除零异常，结果应为本身
    if (div_res != 0x80000000) return 0;

    return 1; // 全部通过返回 1
}

#pragma GCC pop_options

int main() {
    int passed = test_pipeline_hazards();
    
    return (passed) ? 0 : 1;
}
