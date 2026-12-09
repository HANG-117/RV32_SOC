#include "simlib.h"
// ==============================================================================
// test_divtest.c - 乘除法边界与溢出极限测试
//
// 测试重点：
//   1. MUL 低 32 位结果
//   2. MULH / MULHU / MULHSU 高 32 位结果
//   3. DIV / DIVU 的普通情况、除零情况、INT_MIN / -1 溢出情况
//   4. REM / REMU 的普通情况、除零情况、INT_MIN % -1 溢出情况
//   5. 乘除密集依赖链，测试前递与多周期 M 单元配合
//
// 注意：
//   C 语言中的 a / 0、a % 0、INT_MIN / -1、INT_MIN % -1 都是未定义行为。
//   所以本文件对边界除法全部使用内联汇编，直接测试 RISC-V 指令语义。
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// ------------------------------------------------------------------------------
// 测试退出约定：
//   gp = 1  表示通过
//   gp = 2  表示失败
//   a0 = 0  表示通过
//   a0 = 非零失败编号，方便看日志定位失败点
// ------------------------------------------------------------------------------
static void exit_with_result(int fail_code) {
    _exit(fail_code);
}

// ------------------------------------------------------------------------------
// RISC-V M 扩展指令封装
// ------------------------------------------------------------------------------
static inline int32_t rv_mul(int32_t a, int32_t b) {
    int32_t r;
    __asm__ volatile (
        "mul %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline int32_t rv_mulh(int32_t a, int32_t b) {
    int32_t r;
    __asm__ volatile (
        "mulh %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline uint32_t rv_mulhu(uint32_t a, uint32_t b) {
    uint32_t r;
    __asm__ volatile (
        "mulhu %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline int32_t rv_mulhsu(int32_t a, uint32_t b) {
    int32_t r;
    __asm__ volatile (
        "mulhsu %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline int32_t rv_div(int32_t a, int32_t b) {
    int32_t r;
    __asm__ volatile (
        "div %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline uint32_t rv_divu(uint32_t a, uint32_t b) {
    uint32_t r;
    __asm__ volatile (
        "divu %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline int32_t rv_rem(int32_t a, int32_t b) {
    int32_t r;
    __asm__ volatile (
        "rem %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

static inline uint32_t rv_remu(uint32_t a, uint32_t b) {
    uint32_t r;
    __asm__ volatile (
        "remu %0, %1, %2"
        : "=r"(r)
        : "r"(a), "r"(b)
    );
    return r;
}

// ==========================================
// 1. MUL 基础测试
// ==========================================
int test_mul_basic() {
    int32_t a, b, c;

    // 正 * 正
    a = 6; b = 7; c = rv_mul(a, b);
    if (c != 42) return 0;

    // 正 * 负
    a = 100; b = -3; c = rv_mul(a, b);
    if (c != -300) return 0;

    // 负 * 负
    a = -12; b = -5; c = rv_mul(a, b);
    if (c != 60) return 0;

    // 零乘法
    a = 0; b = 12345; c = rv_mul(a, b);
    if (c != 0) return 0;

    // 大数乘法低 32 位：
    // 65536 * 65536 = 2^32，低 32 位为 0
    a = 65536; b = 65536; c = rv_mul(a, b);
    if (c != 0) return 0;

    // 边界乘法：
    // 46340 * 46341 = 2147441940 = 0x7FFF5D14，没有超过 INT32_MAX。
    a = 46340; b = 46341; c = rv_mul(a, b);
    if ((uint32_t)c != 0x7FFF5D14u) return 0;

    return 1;
}

// ==========================================
// 2. MULH / MULHU / MULHSU 高 32 位测试
// ==========================================
int test_mulh() {
    int32_t a, b;
    uint32_t ua, ub;

    int32_t high;
    uint32_t uhigh;

    // MULH: 有符号 * 有符号，取高 32 位
    // 0x40000000 * 0x40000000 = 0x1000000000000000
    // 高 32 位 = 0x10000000
    a = 0x40000000;
    b = 0x40000000;
    high = rv_mulh(a, b);
    if ((uint32_t)high != 0x10000000u) return 0;

    // MULH: -1 * -1 = 1，高 32 位 = 0
    a = -1;
    b = -1;
    high = rv_mulh(a, b);
    if (high != 0) return 0;

    // MULHU: 无符号 * 无符号
    // 0x80000000 * 2 = 0x0000000100000000
    // 高 32 位 = 1
    ua = 0x80000000u;
    ub = 2u;
    uhigh = rv_mulhu(ua, ub);
    if (uhigh != 1u) return 0;

    // MULHSU: 有符号 * 无符号
    //
    // 注意这里很容易写错：
    //   signed(-1) * unsigned(0xffffffff)
    // = -1 * 4294967295
    // = -4294967295
    // = 0xffffffff00000001 in 64-bit two's complement
    // 所以高 32 位应该是 0xffffffff，而不是 0xfffffffe。
    a = -1;
    ub = 0xFFFFFFFFu;
    high = rv_mulhsu(a, ub);
    if ((uint32_t)high != 0xFFFFFFFFu) return 0;

    // 再补一个 MULHSU 用例：
    //   signed(-2) * unsigned(0xffffffff)
    // = -8589934590
    // = 0xfffffffe00000002
    // 高 32 位 = 0xfffffffe
    a = -2;
    ub = 0xFFFFFFFFu;
    high = rv_mulhsu(a, ub);
    if ((uint32_t)high != 0xFFFFFFFEu) return 0;

    return 1;
}

// ==========================================
// 3. DIV / DIVU 除法测试
// ==========================================
int test_div() {
    int32_t a, b, c;
    uint32_t ua, ub, uc;

    // DIV: 有符号除法，向 0 舍入
    a = 100;  b = 3;   c = rv_div(a, b);
    if (c != 33) return 0;

    a = -100; b = 3;   c = rv_div(a, b);
    if (c != -33) return 0;

    a = 100;  b = -3;  c = rv_div(a, b);
    if (c != -33) return 0;

    a = -100; b = -3;  c = rv_div(a, b);
    if (c != 33) return 0;

    // DIV: 除数为 0。
    // RISC-V 规范定义：商 = -1，即全 1。
    a = 42;
    b = 0;
    c = rv_div(a, b);
    if (c != -1) return 0;

    // DIV: INT_MIN / -1 溢出。
    // RISC-V 规范定义：返回被除数本身，即 INT_MIN。
    a = (int32_t)0x80000000u;
    b = -1;
    c = rv_div(a, b);
    if ((uint32_t)c != 0x80000000u) return 0;

    // DIVU: 无符号除法
    ua = 100u;
    ub = 3u;
    uc = rv_divu(ua, ub);
    if (uc != 33u) return 0;

    ua = 0xFFFFFFFFu;
    ub = 2u;
    uc = rv_divu(ua, ub);
    if (uc != 0x7FFFFFFFu) return 0;

    // DIVU: 除数为 0。
    // RISC-V 规范定义：商 = 2^32 - 1，即全 1。
    ua = 42u;
    ub = 0u;
    uc = rv_divu(ua, ub);
    if (uc != 0xFFFFFFFFu) return 0;

    return 1;
}

// ==========================================
// 4. REM / REMU 取余测试
// ==========================================
int test_rem() {
    int32_t a, b, c;
    uint32_t ua, ub, uc;

    // REM: 有符号取余，余数符号跟被除数一致
    a = 100;  b = 3;   c = rv_rem(a, b);
    if (c != 1) return 0;

    a = -100; b = 3;   c = rv_rem(a, b);
    if (c != -1) return 0;

    a = 100;  b = -3;  c = rv_rem(a, b);
    if (c != 1) return 0;

    a = -100; b = -3;  c = rv_rem(a, b);
    if (c != -1) return 0;

    // REM: 除数为 0。
    // RISC-V 规范定义：余数 = 被除数。
    a = 42;
    b = 0;
    c = rv_rem(a, b);
    if (c != 42) return 0;

    // REM: INT_MIN % -1。
    // RISC-V 规范定义：余数 = 0。
    a = (int32_t)0x80000000u;
    b = -1;
    c = rv_rem(a, b);
    if (c != 0) return 0;

    // REMU: 无符号取余
    ua = 100u;
    ub = 3u;
    uc = rv_remu(ua, ub);
    if (uc != 1u) return 0;

    ua = 17u;
    ub = 5u;
    uc = rv_remu(ua, ub);
    if (uc != 2u) return 0;

    ua = 0xFFFFFFFFu;
    ub = 256u;
    uc = rv_remu(ua, ub);
    if (uc != 255u) return 0;

    // REMU: 除数为 0。
    // RISC-V 规范定义：余数 = 被除数。
    ua = 42u;
    ub = 0u;
    uc = rv_remu(ua, ub);
    if (uc != 42u) return 0;

    return 1;
}

// ==========================================
// 5. 乘除密集依赖链
// ==========================================
int test_mul_chain() {
    int32_t a = 3;
    int32_t b = 7;
    int32_t c = 11;
    int32_t d = 13;

    int32_t r1, r2, r3, r4, r5;

    // 每一步依赖前一步结果，用来压 MUL 前递 / stall / ready-valid。
    r1 = rv_mul(a, b);        // 21
    r2 = rv_mul(r1, c);       // 231
    r3 = rv_mul(r2, d);       // 3003
    r4 = rv_mul(r3, a);       // 9009
    r5 = rv_mul(r4, b);       // 63063

    if (r1 != 21) return 0;
    if (r2 != 231) return 0;
    if (r3 != 3003) return 0;
    if (r4 != 9009) return 0;
    if (r5 != 63063) return 0;

    // 交错乘加除，继续制造数据依赖。
    int32_t x = 2;
    int32_t y = 3;
    int32_t z = 4;

    x = rv_mul(x, y) + z;      // 2*3+4 = 10
    y = rv_mul(x, z) - y;      // 10*4-3 = 37
    z = rv_mul(y, x) + z;      // 37*10+4 = 374
    x = rv_div(z, y) - x;      // 374/37=10, 10-10=0

    if (x != 0) return 0;
    if (y != 37) return 0;
    if (z != 374) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int fail_code = 0;

    if (fail_code == 0 && !test_mul_basic()) fail_code = 11;
    if (fail_code == 0 && !test_mulh())      fail_code = 12;
    if (fail_code == 0 && !test_div())       fail_code = 13;
    if (fail_code == 0 && !test_rem())       fail_code = 14;
    if (fail_code == 0 && !test_mul_chain()) fail_code = 15;

    exit_with_result(fail_code);

    return 0;
}

#pragma GCC pop_options
