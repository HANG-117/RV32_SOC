// ==============================================================================
// mem_04_cache.c —— ICache / DCache 定向测试
// ==============================================================================
// 针对 4 KB 直接映射、16 B 行（index = addr[11:4]）的 Cache 组织构造访问模式：
//   1. 行内空间局部性：顺序遍历大于容量的数组
//   2. 同 index 冲突：步长 4096 B 的访问反复互相替换
//   3. 关键字优先：先访问行内最后一个字，再读同行其它字
//   4. 写命中 + 字节 / 半字合并：写直达后行内数据必须同步更新
//   5. 写不分配：写缺失后读回，验证没有把旧行留下来
//   6. MMIO 与缓存访问交替：外设走旁路，不能污染 Cache
// ==============================================================================

#include <stdint.h>
#include "simlib.h"

#define CACHE_BYTES 4096
#define LINE_WORDS  4

// 16 KB，大于 DCache 容量
static volatile uint32_t big[4096];

// 行对齐的小数组
static volatile uint32_t line[LINE_WORDS]  __attribute__((aligned(16)));
static volatile uint32_t crit[LINE_WORDS]  __attribute__((aligned(16)));
static volatile uint32_t fresh[LINE_WORDS] __attribute__((aligned(16)));

// 1. 顺序遍历：每行 4 个字都应该被一次填充覆盖
static void test_sequential(void) {
    for (uint32_t i = 0; i < 4096; i++) big[i] = i * 3u + 1u;

    uint32_t sum1 = 0;
    for (uint32_t i = 0; i < 4096; i++) sum1 += big[i];

    uint32_t sum2 = 0;
    for (uint32_t i = 0; i < 4096; i++) sum2 += big[i];

    CHECK(sum1 == sum2);
    // sum(3i+1), i=0..4095 = 3*4095*4096/2 + 4096 = 25163776
    CHECK(sum1 == 25163776u);
}

// 2. 同 index 冲突：相邻访问地址相差 4096 B，tag 不同、index 相同
static void test_conflict(void) {
    const uint32_t stride = CACHE_BYTES / 4;   // 1024 个字 = 4096 B
    for (uint32_t k = 0; k < 4; k++) big[k * stride] = 0xA0000000u + k;

    for (uint32_t round = 0; round < 64; round++) {
        for (uint32_t k = 0; k < 4; k++) {
            CHECK(big[k * stride] == 0xA0000000u + k);
        }
    }
}

// 3. 关键字优先：第一次访问落在行内第 3 个字
static void test_critical_word(void) {
    for (uint32_t i = 0; i < LINE_WORDS; i++) crit[i] = 0x12340000u + i;

    CHECK(crit[3] == 0x12340003u);   // 缺失，填充从第 3 个字开始
    CHECK(crit[0] == 0x12340000u);   // 同行其余字应已填好
    CHECK(crit[1] == 0x12340001u);
    CHECK(crit[2] == 0x12340002u);
}

// 4. 写命中：整行已在 Cache 中，按字节 / 半字 / 整字改写后再读
static void test_write_hit(void) {
    for (uint32_t i = 0; i < LINE_WORDS; i++) line[i] = 0x11223344u;

    // 先读，把整行装进 DCache
    uint32_t s = 0;
    for (uint32_t i = 0; i < LINE_WORDS; i++) s += line[i];
    CHECK(s == 0x4488CD10u);

    volatile uint8_t  *b = (volatile uint8_t *)line;
    volatile uint16_t *h = (volatile uint16_t *)line;

    b[4] = 0xAA;            // 第 1 个字的最低字节
    CHECK(line[1] == 0x112233AAu);
    b[7] = 0x5A;            // 第 1 个字的最高字节
    CHECK(line[1] == 0x5A2233AAu);
    h[4] = 0xBEEF;          // 第 2 个字的低半字
    CHECK(line[2] == 0x1122BEEFu);
    h[5] = 0xCAFE;          // 第 2 个字的高半字
    CHECK(line[2] == 0xCAFEBEEFu);
    line[3] = 0x55667788u;  // 整字
    CHECK(line[3] == 0x55667788u);

    // 同行未被写的字必须保持原值
    CHECK(line[0] == 0x11223344u);

    // 再整体读一遍，确认行内合并结果稳定
    CHECK(line[1] == 0x5A2233AAu);
    CHECK(line[2] == 0xCAFEBEEFu);
}

// 5. 写不分配：先写未缓存的地址，再读回
static void test_write_miss(void) {
    fresh[0] = 0xDEADBEEFu;
    fresh[1] = 0x01020304u;
    CHECK(fresh[0] == 0xDEADBEEFu);
    CHECK(fresh[1] == 0x01020304u);

    // 读缺失填充后再写，再读
    fresh[2] = 0xFFFFFFFFu;
    CHECK(fresh[2] == 0xFFFFFFFFu);
    *(volatile uint8_t *)&fresh[2] = 0x00;
    CHECK(fresh[2] == 0xFFFFFF00u);
    CHECK(fresh[3] == 0x00000000u);
}

// 6. MMIO 旁路与缓存访问交替
//    只用 UART：Spike 侧有对应的占位外设，可以全程开差分测试。
//    CLINT 的 mtime 单调性由 csr_07_clint_timer_irq 覆盖。
static void test_mmio_mix(void) {
    for (uint32_t i = 0; i < LINE_WORDS; i++) line[i] = 0x0F0F0000u + i;

    for (uint32_t round = 0; round < 8; round++) {
        for (uint32_t i = 0; i < LINE_WORDS; i++) {
            CHECK(line[i] == 0x0F0F0000u + i);
        }
        (void)REG32(UART_STATUS);          // 外设读，走单拍旁路
        REG32(UART_TXDATA) = '.';          // 外设写，走单拍旁路
        CHECK(line[0] == 0x0F0F0000u);
    }
    REG32(UART_TXDATA) = '\n';
}

int main(void) {
    test_sequential();
    test_conflict();
    test_critical_word();
    test_write_hit();
    test_write_miss();
    test_mmio_mix();
    sim_puts("mem_04_cache ok\n");
    return 0;
}
