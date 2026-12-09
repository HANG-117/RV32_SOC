// ==============================================================================
// test_floatemu.c - 定点小数 / 浮点模拟运算测试
// 测试重点：乘法器流水线压力、有符号/无符号混合运算、大量 ALU 操作链、
//          固定点 Q15.16 格式运算、除法密集计算
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// Q15.16 定点数格式: 高16位整数，低16位小数
// 2^16 = 65536 作为缩放因子
#define FIXED_SCALE 65536

// ==========================================
// 1. 定点加法/减法
// ==========================================
int test_fixed_addsub() {
    // 3.5 + 2.25 = 5.75
    int32_t a = (int32_t)(3.5 * FIXED_SCALE);   // 3.5 * 65536 = 229376
    int32_t b = (int32_t)(2.25 * FIXED_SCALE);  // 2.25 * 65536 = 147456
    int32_t c = a + b;  // = 376832 = 5.75 * 65536

    // 整数部分 = c >> 16, 小数部分 = c & 0xFFFF
    int32_t int_part = c >> 16;
    uint32_t frac_part = (uint32_t)c & 0xFFFF;

    if (int_part != 5) return 0;
    // 0.75 * 65536 = 49152
    if (frac_part != 49152) return 0;

    // 10.0 - 3.75 = 6.25
    a = (int32_t)(10.0 * FIXED_SCALE);
    b = (int32_t)(3.75 * FIXED_SCALE);
    c = a - b;
    int_part = c >> 16;
    frac_part = (uint32_t)c & 0xFFFF;
    if (int_part != 6) return 0;
    if (frac_part != 16384) return 0;  // 0.25 * 65536 = 16384

    // 负数: -1.5 + 0.75 = -0.75
    a = (int32_t)(-1.5 * FIXED_SCALE);
    b = (int32_t)(0.75 * FIXED_SCALE);
    c = a + b;
    // c = -49152 = -0.75 * 65536
    if (c != -49152) return 0;

    return 1;
}

// ==========================================
// 2. 定点乘法 (Q15.16 * Q15.16 -> Q15.16)
// ==========================================
static inline int32_t fixed_mul(int32_t a, int32_t b) {
    uint32_t lo;
    int32_t hi;

    // signed 32x32 -> 64:
    //   lo = low 32 bits of a*b
    //   hi = high 32 bits of signed a*b
    //
    // 必须用 "=&r" early-clobber，防止输出寄存器和输入寄存器重叠。
    __asm__ volatile (
        "mul  %0, %2, %3\n\t"
        "mulh %1, %2, %3"
        : "=&r"(lo), "=&r"(hi)
        : "r"(a), "r"(b)
    );

    // Q15.16 * Q15.16 得到 Q30.32，需要右移 16 位回到 Q15.16。
    return (int32_t)(((uint32_t)hi << 16) | (lo >> 16));
}

int test_fixed_mul() {
    int32_t a, b, c;

    // 2.5 * 3.0 = 7.5
    a = (int32_t)(2.5 * FIXED_SCALE);   // 163840
    b = (int32_t)(3.0 * FIXED_SCALE);   // 196608
    c = fixed_mul(a, b);
    if (c != 491520) return 0;

    // 0.5 * 0.5 = 0.25
    a = (int32_t)(0.5 * FIXED_SCALE);   // 32768
    b = (int32_t)(0.5 * FIXED_SCALE);   // 32768
    c = fixed_mul(a, b);
    if (c != 16384) return 0;

    // -1.0 * 2.5 = -2.5
    a = (int32_t)(-1.0 * FIXED_SCALE);
    b = (int32_t)(2.5 * FIXED_SCALE);
    c = fixed_mul(a, b);
    if (c != -163840) return 0;

    // 100.0 * 0.01 ≈ 1.0
    a = (int32_t)(100.0 * FIXED_SCALE);
    b = (int32_t)(0.01 * FIXED_SCALE);  // 655
    c = fixed_mul(a, b);

    int32_t diff = c - FIXED_SCALE;
    if (diff < -500 || diff > 500) return 0;

    return 1;
}

// ==========================================
// 3. 定点除法 (Q15.16 / Q15.16 -> Q15.16)
// ==========================================

// 计算 abs(x)，避免 -INT32_MIN 的未定义行为。
static inline uint32_t abs_i32_to_u32(int32_t x) {
    if (x >= 0) {
        return (uint32_t)x;
    } else {
        return (~(uint32_t)x) + 1u;
    }
}

// 计算 (ua << 16) / ub。
// 为了避免 -nostdlib 下引入 __divdi3，这里不用 64-bit 除法。
// 这是一个 48-bit numerator / 32-bit denominator 的二进制长除法。
static uint32_t div_u48_by_u32(uint32_t ua, uint32_t ub) {
    if (ub == 0) return 0xffffffffu;

    uint32_t num_hi = ua >> 16;  // numerator 的 bit[47:32]
    uint32_t num_lo = ua << 16;  // numerator 的 bit[31:0]

    uint32_t rem = 0;
    uint32_t q = 0;

    // 先处理高 16 位。正常 Q15.16 测试不会产生超过 32-bit 的商。
    for (int i = 15; i >= 0; i--) {
        rem = (rem << 1) | ((num_hi >> i) & 1u);

        if (rem >= ub) {
            // 说明商的 bit[32] 以上会被置位，32-bit 结果溢出。
            // 当前测试不会走到这里；这里做饱和保护。
            return 0xffffffffu;
        }
    }

    // 再处理低 32 位，得到 32-bit 商。
    for (int i = 31; i >= 0; i--) {
        rem = (rem << 1) | ((num_lo >> i) & 1u);

        if (rem >= ub) {
            rem -= ub;
            q |= (1u << i);
        }
    }

    return q;
}

int32_t fixed_div(int32_t a, int32_t b) {
    if (b == 0) return 0x7fffffff;

    int neg = ((a < 0) ^ (b < 0));

    uint32_t ua = abs_i32_to_u32(a);
    uint32_t ub = abs_i32_to_u32(b);

    uint32_t uq = div_u48_by_u32(ua, ub);

    if (neg) {
        return -(int32_t)uq;
    } else {
        return (int32_t)uq;
    }
}

int test_fixed_div() {
    int32_t a, b, c;

    // 7.5 / 2.5 = 3.0
    a = (int32_t)(7.5 * FIXED_SCALE);
    b = (int32_t)(2.5 * FIXED_SCALE);
    c = fixed_div(a, b);
    if (c != (int32_t)(3.0 * FIXED_SCALE)) return 0;

    // 1.0 / 3.0 = 0.3333...
    a = (int32_t)(1.0 * FIXED_SCALE);
    b = (int32_t)(3.0 * FIXED_SCALE);
    c = fixed_div(a, b);
    int32_t expected = 65536 / 3;  // 21845
    int32_t diff = c - expected;
    if (diff < -2 || diff > 2) return 0;

    // 0.5 / 0.25 = 2.0
    a = (int32_t)(0.5 * FIXED_SCALE);
    b = (int32_t)(0.25 * FIXED_SCALE);
    c = fixed_div(a, b);
    if (c != (int32_t)(2.0 * FIXED_SCALE)) return 0;

    return 1;
}

// ==========================================
// 4. 平方根 (牛顿迭代法)
// ==========================================
int32_t fixed_sqrt(int32_t x) {
    if (x <= 0) return 0;

    int32_t guess = x;
    // 牛顿迭代: guess = (guess + x/guess) / 2
    for (int i = 0; i < 10; i++) {
        if (guess == 0) break;
        int32_t quotient = fixed_div(x, guess);
        guess = (guess + quotient) >> 1;  // 除以 2
    }
    return guess;
}

int test_fixed_sqrt() {
    int32_t x, result;

    // sqrt(4.0) = 2.0
    x = (int32_t)(4.0 * FIXED_SCALE);
    result = fixed_sqrt(x);
    int32_t expected = (int32_t)(2.0 * FIXED_SCALE);
    int32_t diff = result - expected;
    if (diff < -1000 || diff > 1000) return 0;

    // sqrt(2.0) ≈ 1.4142
    x = (int32_t)(2.0 * FIXED_SCALE);
    result = fixed_sqrt(x);
    expected = (int32_t)(1.4142 * FIXED_SCALE);
    diff = result - expected;
    if (diff < -2000 || diff > 2000) return 0;

    // sqrt(100.0) = 10.0
    x = (int32_t)(100.0 * FIXED_SCALE);
    result = fixed_sqrt(x);
    expected = (int32_t)(10.0 * FIXED_SCALE);
    diff = result - expected;
    if (diff < -1000 || diff > 1000) return 0;

    return 1;
}

// ==========================================
// 5. 三角函数近似 (泰勒级数 sin)
// ==========================================
int32_t fixed_sin(int32_t angle) {
    // 使用泰勒展开: sin(x) ≈ x - x^3/6 + x^5/120
    int32_t x = angle;
    int32_t x2 = fixed_mul(x, x);
    int32_t x3 = fixed_mul(x2, x);
    int32_t x5 = fixed_mul(x3, x2);

    // x - x^3/6
    int32_t six = (int32_t)(6.0 * FIXED_SCALE);
    int32_t term2 = fixed_div(x3, six);
    int32_t result = x - term2;

    // + x^5/120
    int32_t one_twenty = (int32_t)(120.0 * FIXED_SCALE);
    int32_t term3 = fixed_div(x5, one_twenty);
    result = result + term3;

    return result;
}

int test_trig() {
    int32_t angle, result;

    // sin(0) = 0
    angle = 0;
    result = fixed_sin(angle);
    if (result != 0) return 0;

    // sin(pi/6) = 0.5 (angle = pi/6 ≈ 0.5236 rad)
    angle = (int32_t)(0.5236 * FIXED_SCALE);
    result = fixed_sin(angle);
    int32_t expected = (int32_t)(0.5 * FIXED_SCALE);
    int32_t diff = result - expected;
    if (diff < -3000 || diff > 3000) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_fixed_addsub()) passed = 0;
    if (!test_fixed_mul())    passed = 0;
    if (!test_fixed_div())    passed = 0;
    if (!test_fixed_sqrt())   passed = 0;
    if (!test_trig())         passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
