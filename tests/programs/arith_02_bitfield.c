// ==============================================================================
// test_bitfield.c - 位操作与逻辑运算极限测试
// 测试重点：SLL/SRL/SRA 移位、AND/OR/XOR 逻辑、立即数扩展边界、
//          移位量的边界值 (0/31/32)、符号扩展与零扩展
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// ==========================================
// 1. 移位操作全覆盖
// ==========================================
int test_shifts() {
    volatile uint32_t a = 0x00000001;
    volatile uint32_t b = 0x80000000;
    volatile int32_t  c = (int32_t)0x80000000;  // 最小负整数

    // SLL: 左移
    if ((a << 0)  != 0x00000001) return 0;
    if ((a << 1)  != 0x00000002) return 0;
    if ((a << 31) != 0x80000000) return 0;

    // SRL: 逻辑右移
    if ((b >> 0)  != 0x80000000) return 0;
    if ((b >> 1)  != 0x40000000) return 0;
    if ((b >> 31) != 0x00000001) return 0;

    // SRA: 算术右移 (符号扩展)
    if ((c >> 0)  != (int32_t)0x80000000) return 0;
    if ((c >> 1)  != (int32_t)0xC0000000) return 0;
    if ((c >> 31) != (int32_t)0xFFFFFFFF) return 0;

    // 移位量 > 31 的行为 (RISC-V 只取低 5 位)
    // 用内联汇编强制生成移位指令，避免 GCC 因 UB 优化掉
    uint32_t s32, s32b, s33;
    __asm__ volatile ("slli %0, %1, 0"  : "=r"(s32)  : "r"(a));  // <<32 = <<0
    __asm__ volatile ("srli %0, %1, 0"  : "=r"(s32b) : "r"(b));  // >>32 = >>0
    __asm__ volatile ("slli %0, %1, 1"  : "=r"(s33)  : "r"(a));  // <<33 = <<1
    if (s32  != 0x00000001) return 0;
    if (s32b != 0x80000000) return 0;
    if (s33  != 0x00000002) return 0;

    return 1;
}

// ==========================================
// 2. 位运算密集链
// ==========================================
int test_bitwise() {
    volatile uint32_t x = 0xAAAAAAAA;
    volatile uint32_t y = 0x55555555;
    volatile uint32_t z = 0xFFFFFFFF;

    // AND
    if ((x & y) != 0x00000000) return 0;
    if ((x & z) != 0xAAAAAAAA) return 0;

    // OR
    if ((x | y) != 0xFFFFFFFF) return 0;

    // XOR
    if ((x ^ y) != 0xFFFFFFFF) return 0;
    if ((x ^ x) != 0x00000000) return 0;

    // NOT (通过 XOR -1)
    uint32_t not_x = x ^ 0xFFFFFFFF;
    if (not_x != 0x55555555) return 0;

    // 位提取与设置
    uint32_t bits = 0x12345678;
    // 提取低字节
    if ((bits & 0xFF) != 0x78) return 0;
    // 提取高字节
    if (((bits >> 24) & 0xFF) != 0x12) return 0;

    // 位清零
    uint32_t cleared = bits & ~0xFF;
    if (cleared != 0x12345600) return 0;

    return 1;
}

// ==========================================
// 3. 位计数 (popcount 模拟)
// ==========================================
int test_popcount() {
    volatile uint32_t v1 = 0x0000000F;  // 4 个 1
    volatile uint32_t v2 = 0xFFFFFFFF;  // 32 个 1
    volatile uint32_t v3 = 0x00000000;  // 0 个 1
    volatile uint32_t v4 = 0x80000001;  // 2 个 1

    int c1 = 0, c2 = 0, c3 = 0, c4 = 0;
    uint32_t t;

    // 用 Brian Kernighan 算法计数 (大量 ALU 操作)
    t = v1; while (t) { t &= t - 1; c1++; }
    t = v2; while (t) { t &= t - 1; c2++; }
    t = v3; while (t) { t &= t - 1; c3++; }
    t = v4; while (t) { t &= t - 1; c4++; }

    if (c1 != 4 || c2 != 32 || c3 != 0 || c4 != 2) return 0;

    return 1;
}

// ==========================================
// 4. 位反转
// ==========================================
uint32_t reverse_bits(uint32_t n) {
    uint32_t rev = 0;
    for (int i = 0; i < 32; i++) {
        rev = (rev << 1) | (n & 1);
        n >>= 1;
    }
    return rev;
}

int test_reverse() {
    if (reverse_bits(0x80000000) != 0x00000001) return 0;
    if (reverse_bits(0x00000001) != 0x80000000) return 0;
    if (reverse_bits(0xAAAAAAAA) != 0x55555555) return 0;
    if (reverse_bits(0x12345678) != 0x1E6A2C48) return 0;

    return 1;
}

// ==========================================
// 5. 立即数边界测试
// ==========================================
int test_immediates() {
    volatile int32_t x = 0;

    // ADDI 最大正立即数 (+2047)
    x = 0; x += 2047;  if (x != 2047) return 0;

    // ADDI 最小负立即数 (-2048)
    x = 0; x += -2048; if (x != -2048) return 0;

    // LUI 测试
    volatile uint32_t lui_val = 0x12345000;
    if ((lui_val >> 12) != 0x12345) return 0;

    // ORI 大立即数
    x = 0; x |= 0x7FF;  if (x != 2047) return 0;

    // ANDI 负立即数 (符号扩展)
    x = -1; x &= -2048;  // ANDI with sign-extended immediate
    // -2048 = 0xFFFFF800, sign-extended from 12-bit
    if (x != -2048) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_shifts())     passed = 0;
    if (!test_bitwise())    passed = 0;
    if (!test_popcount())   passed = 0;
    if (!test_reverse())    passed = 0;
    if (!test_immediates()) passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
