// ==============================================================================
// test_memcpy_bench.c - 内存块操作压力测试
// 测试重点：连续 Store 后连续 Load、不同块大小、Store Buffer 排空、
//          写后读前递、字节/半字/字混合搬运
// ==============================================================================

#include <stdint.h>

#pragma GCC push_options
#pragma GCC optimize ("O0")

#define BLOCK_SIZE 256
uint8_t  src8[BLOCK_SIZE];
uint8_t  dst8[BLOCK_SIZE];
uint32_t src32[BLOCK_SIZE / 4];
uint32_t dst32[BLOCK_SIZE / 4];

// ==========================================
// 1. 逐字节 memcpy (最密集 Load/Store)
// ==========================================
void memcpy_byte(uint8_t* dst, uint8_t* src, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = src[i];
    }
}

// ==========================================
// 2. 逐字 memcpy (32-bit 批量)
// ==========================================
void memcpy_word(uint32_t* dst, uint32_t* src, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = src[i];
    }
}

// ==========================================
// 3. 交错读写 (Store-Load 交替)
// ==========================================
void memcpy_interleaved(uint32_t* dst, uint32_t* src, int n) {
    for (int i = 0; i < n; i++) {
        uint32_t v = src[i];   // Load
        dst[i] = v;            // Store (紧接 Load)
        // 下一次循环的 src[i+1] Load 紧接上一次 dst[i] Store
    }
}

// ==========================================
// 4. 内存填充 (连续 Store 流)
// ==========================================
void memset32(uint32_t* dst, uint32_t val, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = val;
    }
}

void memset8(uint8_t* dst, uint8_t val, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = val;
    }
}

// ==========================================
// 5. 内存模式填充 (递增/递减模式)
// ==========================================
void fill_pattern_inc(uint32_t* dst, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = (uint32_t)(0xDEAD0000 + i);
    }
}

void fill_pattern_xor(uint32_t* dst, int n) {
    for (int i = 0; i < n; i++) {
        dst[i] = (uint32_t)(i ^ (i << 8) ^ (i << 16));
    }
}

// ==========================================
// 6. 内存校验和 (全读)
// ==========================================
uint32_t checksum32(uint32_t* data, int n) {
    uint32_t sum = 0;
    for (int i = 0; i < n; i++) {
        sum += data[i];
    }
    return sum;
}

uint32_t checksum8(uint8_t* data, int n) {
    uint32_t sum = 0;
    for (int i = 0; i < n; i++) {
        sum += data[i];
    }
    return sum;
}

// ==========================================
// 7. 乒乓缓冲区 (双缓冲切换)
// ==========================================
int test_pingpong() {
    uint32_t buf_a[64];
    uint32_t buf_b[64];
    uint32_t* read_buf;
    uint32_t* write_buf;

    // 第一轮: A写 B读
    write_buf = buf_a;
    fill_pattern_inc(write_buf, 64);
    read_buf = buf_a;
    uint32_t ck1 = checksum32(read_buf, 64);

    // 第二轮: B写 A读 (验证 A 没被破坏)
    write_buf = buf_b;
    fill_pattern_xor(write_buf, 64);
    uint32_t ck2 = checksum32(buf_a, 64);  // A 的值应该不变
    if (ck2 != ck1) return 0;

    // 验证 B 的校验和
    uint32_t ck3 = checksum32(buf_b, 64);
    // B 的填充: i ^ (i<<8) ^ (i<<16)
    uint32_t expected = 0;
    for (int i = 0; i < 64; i++) {
        expected += (uint32_t)(i ^ (i << 8) ^ (i << 16));
    }
    if (ck3 != expected) return 0;

    return 1;
}

// ==========================================
// 主测试
// ==========================================
int main() {
    int passed = 1;

    // --- 测试 1: 逐字节 memcpy ---
    for (int i = 0; i < BLOCK_SIZE; i++) src8[i] = (uint8_t)(i * 3 + 7);
    for (int i = 0; i < BLOCK_SIZE; i++) dst8[i] = 0;
    memcpy_byte(dst8, src8, BLOCK_SIZE);
    for (int i = 0; i < BLOCK_SIZE; i++) {
        if (dst8[i] != src8[i]) { passed = 0; break; }
    }

    // --- 测试 2: 逐字 memcpy ---
    for (int i = 0; i < BLOCK_SIZE / 4; i++) src32[i] = 0x10000000 + i * 13;
    for (int i = 0; i < BLOCK_SIZE / 4; i++) dst32[i] = 0;
    memcpy_word(dst32, src32, BLOCK_SIZE / 4);
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        if (dst32[i] != src32[i]) { passed = 0; break; }
    }

    // --- 测试 3: 交错读写 ---
    for (int i = 0; i < BLOCK_SIZE / 4; i++) src32[i] = 0xAAAA0000 + i;
    for (int i = 0; i < BLOCK_SIZE / 4; i++) dst32[i] = 0;
    memcpy_interleaved(dst32, src32, BLOCK_SIZE / 4);
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        if (dst32[i] != src32[i]) { passed = 0; break; }
    }

    // --- 测试 4: 内存填充 ---
    memset32(dst32, 0xCAFEBABE, BLOCK_SIZE / 4);
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        if (dst32[i] != 0xCAFEBABE) { passed = 0; break; }
    }

    memset8(dst8, 0x5A, BLOCK_SIZE);
    for (int i = 0; i < BLOCK_SIZE; i++) {
        if (dst8[i] != 0x5A) { passed = 0; break; }
    }

    // --- 测试 5: 模式填充 + 校验 ---
    fill_pattern_inc(dst32, BLOCK_SIZE / 4);
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        if (dst32[i] != (uint32_t)(0xDEAD0000 + i)) { passed = 0; break; }
    }

    fill_pattern_xor(dst32, BLOCK_SIZE / 4);
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        if (dst32[i] != (uint32_t)(i ^ (i << 8) ^ (i << 16))) { passed = 0; break; }
    }

    // --- 测试 6: 校验和 ---
    uint32_t ck = checksum32(dst32, BLOCK_SIZE / 4);
    uint32_t ck_expected = 0;
    for (int i = 0; i < BLOCK_SIZE / 4; i++) {
        ck_expected += (uint32_t)(i ^ (i << 8) ^ (i << 16));
    }
    if (ck != ck_expected) passed = 0;

    // --- 测试 7: 乒乓缓冲 ---
    if (!test_pingpong()) passed = 0;

    // --- 结果 ---
    return (passed) ? 0 : 1;
}

#pragma GCC pop_options
