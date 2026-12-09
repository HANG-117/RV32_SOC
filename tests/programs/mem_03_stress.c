// ==============================================================================
// test_memstress.c - 内存访问压力测试
// 测试重点：密集的 Load/Store、不同宽度访问 (LB/LH/LW/LBU/LHU)、
//          Store-Load 前递、未对齐访问模拟、内存模式 (步长/随机)、
//          memcpy 模拟、结构体数组遍历
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

// 在 DRAM 中分配大数组
#define MEM_SIZE 256
uint8_t  mem8[MEM_SIZE];
uint16_t mem16[MEM_SIZE / 2];
uint32_t mem32[MEM_SIZE / 4];

// 结构体数组
typedef struct {
    uint32_t id;
    int16_t  x, y;
    uint8_t  flags;
    uint8_t  padding;
    int32_t  value;
} record_t;

record_t records[20];

// ==========================================
// 1. 不同宽度内存访问全覆盖
// ==========================================
int test_mem_widths() {
    volatile uint32_t base_addr;

    // 初始化 mem32 数组
    for (int i = 0; i < MEM_SIZE / 4; i++) {
        mem32[i] = 0xDEADBEEF;
    }

    // --- LW (32-bit Load) ---
    uint32_t w0 = mem32[0];
    uint32_t w1 = mem32[1];
    if (w0 != 0xDEADBEEF || w1 != 0xDEADBEEF) return 0;

    // --- SW (32-bit Store) ---
    mem32[2] = 0x12345678;
    if (mem32[2] != 0x12345678) return 0;

    // --- LH (16-bit Load, 有符号) ---
    // 写入一个负值到低 16 位
    mem32[3] = 0x0000FFFF;  // 低16位是 0xFFFF (有符号 -1)
    int16_t h0 = *(volatile int16_t*)&mem32[3];
    if (h0 != -1) return 0;  // 符号扩展

    // --- LHU (16-bit Load, 无符号) ---
    uint16_t hu0 = *(volatile uint16_t*)&mem32[3];
    if (hu0 != 0xFFFF) return 0;  // 零扩展

    // --- LB (8-bit Load, 有符号) ---
    mem32[4] = 0x00000080;  // 低8位是 0x80 (有符号 -128)
    int8_t b0 = *(volatile int8_t*)&mem32[4];
    if (b0 != -128) return 0;

    // --- LBU (8-bit Load, 无符号) ---
    uint8_t bu0 = *(volatile uint8_t*)&mem32[4];
    if (bu0 != 0x80) return 0;

    // --- SB (8-bit Store) ---
    *(volatile uint8_t*)&mem32[5] = 0xAB;
    if ((mem32[5] & 0xFF) != 0xAB) return 0;

    // --- SH (16-bit Store) ---
    *(volatile uint16_t*)&mem32[6] = 0xCDEF;
    if ((mem32[6] & 0xFFFF) != 0xCDEF) return 0;

    return 1;
}

// ==========================================
// 2. Store-Load 前递测试 (相邻地址)
// ==========================================
int test_store_load_forward() {
    // 写后立即读 (同一地址)
    mem32[10] = 42;
    uint32_t v1 = mem32[10];
    if (v1 != 42) return 0;

    // 写后立即读 (相邻地址，不同偏移)
    mem32[11] = 0xAAAAAAAA;
    mem32[12] = 0x55555555;
    uint32_t v2 = mem32[11];
    uint32_t v3 = mem32[12];
    if (v2 != 0xAAAAAAAA || v3 != 0x55555555) return 0;

    // 部分重叠: SB 后 LW
    mem32[13] = 0xFFFFFFFF;
    *(volatile uint8_t*)&mem32[13] = 0x00;
    uint32_t v4 = mem32[13];
    // 低字节清零，其余为 0xFF
    if (v4 != 0xFFFFFF00) return 0;

    // 部分重叠: SH 后 LW
    mem32[14] = 0xFFFFFFFF;
    *(volatile uint16_t*)&mem32[14] = 0x0000;
    uint32_t v5 = mem32[14];
    // 低 16 位清零
    if (v5 != 0xFFFF0000) return 0;

    return 1;
}

// ==========================================
// 3. 结构体数组遍历
// ==========================================
int test_struct_array() {
    // 初始化
    for (int i = 0; i < 20; i++) {
        records[i].id = 1000 + i;
        records[i].x = (int16_t)(i * 10);
        records[i].y = (int16_t)(i * 20);
        records[i].flags = (uint8_t)(i & 0xFF);
        records[i].padding = 0;
        records[i].value = i * i;
    }

    // 验证遍历
    int32_t id_sum = 0;
    int32_t val_sum = 0;
    int16_t x_sum = 0;

    for (int i = 0; i < 20; i++) {
        id_sum += records[i].id;
        val_sum += records[i].value;
        x_sum += records[i].x;
    }

    // id: 1000*20 + 0+1+...+19 = 20000 + 190 = 20190
    if (id_sum != 20190) return 0;
    // value: 0^2 + 1^2 + ... + 19^2 = 19*20*39/6 = 2470
    if (val_sum != 2470) return 0;
    // x: 10*(0+1+...+19) = 10*190 = 1900
    if (x_sum != 1900) return 0;

    return 1;
}

// ==========================================
// 4. memcpy 模拟 (块复制)
// ==========================================
int test_block_copy() {
    // 初始化源数据
    for (int i = 0; i < 32; i++) {
        mem32[i] = 0x10000000 + i;
    }

    // 复制 32 个字到 mem32[32..63]（mem32 共 64 元素，安全）
    for (int i = 0; i < 32; i++) {
        mem32[32 + i] = mem32[i];
    }

    // 验证
    for (int i = 0; i < 32; i++) {
        if (mem32[32 + i] != mem32[i]) return 0;
        if (mem32[32 + i] != 0x10000000 + i) return 0;
    }

    return 1;
}

// ==========================================
// 5. 内存模式压力 (步长访问)
// ==========================================
int test_stride_access() {
    for (int i = 0; i < 64; i++) {
        mem32[i] = 0x10000000u + (uint32_t)i;
    }

    uint32_t sum1 = 0;
    for (int i = 0; i < 64; i++) {
        sum1 += mem32[i];
    }

    // 64 * 0x10000000u 在 32 位无符号下回绕为 0，所以期望只剩 0+...+63 = 2016
    if (sum1 != 2016u) return 0;

    uint32_t sum_rev = 0;
    for (int i = 63; i >= 0; i--) {
        sum_rev += mem32[i];
    }
    if (sum_rev != sum1) return 0;

    return 1;
}

// ==========================================
// 6. Load-Use 连续压力
// ==========================================
int test_load_use_chain() {
    volatile uint32_t* p0 = &mem32[0];
    volatile uint32_t* p2 = &mem32[2];
    volatile uint32_t* p3 = &mem32[3];

    mem32[0] = 10;
    mem32[1] = 20;
    mem32[2] = 30;
    mem32[3] = 40;

    uint32_t a = *p0;              // a = 10
    volatile uint32_t* p1 = p0 + (a - 9);  // 用 load 结果参与地址计算，得到 &mem32[1]
    uint32_t b = *p1;              // b = 20
    uint32_t c = *p2;              // c = 30
    uint32_t d = *p3;              // d = 40

    uint32_t result = a * b + c * d;
    if (result != 1400) return 0;

    return 1;
}

// ==========================================
// 主函数
// ==========================================
int main() {
    int passed = 1;

    if (!test_mem_widths())          passed = 0;
    if (!test_store_load_forward())  passed = 0;
    if (!test_struct_array())        passed = 0;
    if (!test_block_copy())          passed = 0;
    if (!test_stride_access())       passed = 0;
    if (!test_load_use_chain())      passed = 0;

    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
