#include "simlib.h"
// ==============================================================================
// test_memmove.c - 内存重叠搬运与 Store/Load 压力测试
//
// 测试重点：
//   1. byte 粒度 memmove 前向 / 后向重叠复制
//   2. word 粒度 memmove 前向 / 后向重叠复制
//   3. 写后立即读
//   4. SB / SH / SW 与 LBU / LHU / LW 的混合宽度访问
//   5. 连续 store 压力
//   6. 大块清零验证
//
// 注意：
//   C 语言里用 uint16_t* 去别名访问 uint32_t[] 有潜在别名风险。
//   所以涉及字节/半字精确测试的部分，使用内联汇编 sb/sh/lbu/lhu 直接测指令行为。
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

uint8_t  buf8[256];
uint32_t buf32[128];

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
// 精确测试 byte / halfword 的 helper。
// 这些 helper 直接生成 RISC-V 的 sb/sh/lbu/lhu，避免 C 指针别名不确定性。
// ------------------------------------------------------------------------------
static inline void rv_sb(void* addr, uint8_t value) {
    __asm__ volatile (
        "sb %1, 0(%0)"
        :
        : "r"(addr), "r"((uint32_t)value)
        : "memory"
    );
}

static inline void rv_sh(void* addr, uint16_t value) {
    __asm__ volatile (
        "sh %1, 0(%0)"
        :
        : "r"(addr), "r"((uint32_t)value)
        : "memory"
    );
}

static inline uint8_t rv_lbu(const void* addr) {
    uint32_t value;
    __asm__ volatile (
        "lbu %0, 0(%1)"
        : "=r"(value)
        : "r"(addr)
        : "memory"
    );
    return (uint8_t)value;
}

static inline uint16_t rv_lhu(const void* addr) {
    uint32_t value;
    __asm__ volatile (
        "lhu %0, 0(%1)"
        : "=r"(value)
        : "r"(addr)
        : "memory"
    );
    return (uint16_t)value;
}

// ==========================================
// 1. memmove 前向复制
//
// dst < src 时，从低地址到高地址复制是安全的。
// ==========================================
void memmove_forward_u8(uint8_t* buf, int dst_off, int src_off, int len) {
    for (int i = 0; i < len; i++) {
        buf[dst_off + i] = buf[src_off + i];
    }
}

// ==========================================
// 2. memmove 后向复制
//
// dst > src 且区域重叠时，必须从高地址到低地址复制。
// ==========================================
void memmove_backward_u8(uint8_t* buf, int dst_off, int src_off, int len) {
    for (int i = len - 1; i >= 0; i--) {
        buf[dst_off + i] = buf[src_off + i];
    }
}

// ==========================================
// 3. 32-bit 粒度重叠搬运
// ==========================================
void memmove_forward_u32(uint32_t* buf, int dst_off, int src_off, int len) {
    for (int i = 0; i < len; i++) {
        buf[dst_off + i] = buf[src_off + i];
    }
}

void memmove_backward_u32(uint32_t* buf, int dst_off, int src_off, int len) {
    for (int i = len - 1; i >= 0; i--) {
        buf[dst_off + i] = buf[src_off + i];
    }
}

// ==========================================
// 4. 写后立即读
// ==========================================
int test_same_addr_forward() {
    volatile uint32_t arr[32];

    // SW 后立即 LW，同地址
    arr[0] = 0x12345678u;
    if (arr[0] != 0x12345678u) return 0;

    arr[0] = 0xDEADBEEFu;
    arr[1] = 0xCAFEBABEu;
    if (arr[0] != 0xDEADBEEFu) return 0;
    if (arr[1] != 0xCAFEBABEu) return 0;

    // 相邻地址写后读
    arr[5] = 100u;
    arr[6] = 200u;
    if (arr[5] != 100u) return 0;
    if (arr[6] != 200u) return 0;

    // SB 后 LW，测试 byte enable 和小端序。
    // 0xFFFFFFFF 的最低字节写成 0x00 后，应为 0xFFFFFF00。
    arr[10] = 0xFFFFFFFFu;
    rv_sb((void*)&arr[10], 0x00u);
    if (arr[10] != 0xFFFFFF00u) return 0;

    // SH 后 LW，最低半字清零后，应为 0xFFFF0000。
    arr[11] = 0xFFFFFFFFu;
    rv_sh((void*)&arr[11], 0x0000u);
    if (arr[11] != 0xFFFF0000u) return 0;

    // SW 后 LBU，测试小端序：
    // 0xABCD1234 在小端内存中依次为 34 12 CD AB。
    arr[12] = 0xABCD1234u;
    uint8_t b0 = rv_lbu((const void*)((const uint8_t*)&arr[12] + 0));
    uint8_t b1 = rv_lbu((const void*)((const uint8_t*)&arr[12] + 1));
    uint8_t b2 = rv_lbu((const void*)((const uint8_t*)&arr[12] + 2));
    uint8_t b3 = rv_lbu((const void*)((const uint8_t*)&arr[12] + 3));

    if (b0 != 0x34u) return 0;
    if (b1 != 0x12u) return 0;
    if (b2 != 0xCDu) return 0;
    if (b3 != 0xABu) return 0;

    return 1;
}

// ==========================================
// 5. Store burst 压力
// ==========================================
int test_store_burst() {
    volatile uint32_t arr[128];

    // 连续 128 个 SW，不插入显式 load。
    for (int i = 0; i < 128; i++) {
        arr[i] = (uint32_t)i * 0x01010101u;
    }

    // 再读回来验证。
    for (int i = 0; i < 128; i++) {
        if (arr[i] != ((uint32_t)i * 0x01010101u)) return 0;
    }

    return 1;
}

// ==========================================
// 6. 混合宽度读写
// ==========================================
int test_mixed_width() {
    volatile uint32_t arr[16];

    for (int i = 0; i < 16; i++) {
        arr[i] = 0;
    }

    // SW
    arr[0] = 0xDEADBEEFu;

    // SH 到 arr[1] 的低半字
    rv_sh((void*)&arr[1], 0xABCDu);

    // SB 到 arr[2] 的低字节
    rv_sb((void*)&arr[2], 0x12u);

    // SW
    arr[3] = 0x12345678u;

    // SH 到 arr[4] 的低半字
    rv_sh((void*)&arr[4], 0xFEDCu);

    // SB 到 arr[5] 的低字节
    rv_sb((void*)&arr[5], 0x9Au);

    // 验证整字和部分宽度读取。
    if (arr[0] != 0xDEADBEEFu) return 0;
    if (rv_lhu((const void*)&arr[1]) != 0xABCDu) return 0;
    if (rv_lbu((const void*)&arr[2]) != 0x12u) return 0;
    if (arr[3] != 0x12345678u) return 0;
    if (rv_lhu((const void*)&arr[4]) != 0xFEDCu) return 0;
    if (rv_lbu((const void*)&arr[5]) != 0x9Au) return 0;

    // 确认相邻整字没有被错误破坏。
    if (arr[0] != 0xDEADBEEFu) return 0;
    if (arr[3] != 0x12345678u) return 0;

    return 1;
}

// ==========================================
// 7. 滑动窗口复制
// ==========================================
int test_sliding_window() {
    uint8_t buf[100];

    for (int i = 0; i < 100; i++) {
        buf[i] = (uint8_t)i;
    }

    // 将 buf[0..89] 整体移动到 buf[10..99]。
    // 这是 dst > src 的重叠搬运，所以必须从后往前复制。
    int shift = 10;
    for (int i = 89; i >= 0; i--) {
        buf[i + shift] = buf[i];
    }

    // 头部未变。
    if (buf[0] != 0u) return 0;
    if (buf[1] != 1u) return 0;
    if (buf[9] != 9u) return 0;

    // 搬运后的区域。
    if (buf[10] != 0u) return 0;
    if (buf[20] != 10u) return 0;
    if (buf[99] != 89u) return 0;

    return 1;
}

// ==========================================
// 8. 批量内存清零后验证
// ==========================================
int test_bulk_zero() {
    volatile uint32_t arr[256];

    for (int i = 0; i < 256; i++) {
        arr[i] = 0xFFFFFFFFu;
    }

    for (int i = 0; i < 256; i++) {
        arr[i] = 0u;
    }

    for (int i = 0; i < 256; i++) {
        if (arr[i] != 0u) return 0;
    }

    return 1;
}

// ==========================================
// 主测试
// ==========================================
int main() {
    int fail_code = 0;

    // --- 测试 1: byte 前向重叠复制，dst < src ---
    for (int i = 0; i < 256; i++) {
        buf8[i] = (uint8_t)i;
    }

    memmove_forward_u8(buf8, 0, 10, 50);  // [10..59] -> [0..49]

    for (int i = 0; i < 50; i++) {
        if (buf8[i] != (uint8_t)(i + 10)) {
            fail_code = 11;
            break;
        }
    }

    // --- 测试 2: byte 后向重叠复制，dst > src ---
    if (fail_code == 0) {
        for (int i = 0; i < 256; i++) {
            buf8[i] = (uint8_t)i;
        }

        memmove_backward_u8(buf8, 20, 0, 50);  // [0..49] -> [20..69]

        for (int i = 0; i < 50; i++) {
            if (buf8[20 + i] != (uint8_t)i) {
                fail_code = 12;
                break;
            }
        }
    }

    // --- 测试 3: 32-bit 前向重叠复制，dst < src ---
    if (fail_code == 0) {
        for (int i = 0; i < 128; i++) {
            buf32[i] = (uint32_t)(i * 100);
        }

        memmove_forward_u32(buf32, 0, 5, 30);  // [5..34] -> [0..29]

        for (int i = 0; i < 30; i++) {
            if (buf32[i] != (uint32_t)((i + 5) * 100)) {
                fail_code = 13;
                break;
            }
        }
    }

    // --- 测试 4: 32-bit 后向重叠复制，dst > src ---
    if (fail_code == 0) {
        for (int i = 0; i < 128; i++) {
            buf32[i] = (uint32_t)(i * 100);
        }

        memmove_backward_u32(buf32, 5, 0, 30);  // [0..29] -> [5..34]

        for (int i = 0; i < 30; i++) {
            if (buf32[5 + i] != (uint32_t)(i * 100)) {
                fail_code = 14;
                break;
            }
        }
    }

    // --- 测试 5-9 ---
    if (fail_code == 0 && !test_same_addr_forward()) fail_code = 21;
    if (fail_code == 0 && !test_store_burst())       fail_code = 22;
    if (fail_code == 0 && !test_mixed_width())       fail_code = 23;
    if (fail_code == 0 && !test_sliding_window())    fail_code = 24;
    if (fail_code == 0 && !test_bulk_zero())         fail_code = 25;

    exit_with_result(fail_code);

    return 0;
}

#pragma GCC pop_options
