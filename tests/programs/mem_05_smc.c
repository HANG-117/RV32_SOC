// ==============================================================================
// mem_05_smc.c —— 取指 / 数据一致性（DCache 写直达 -> ICache 作废）
// ==============================================================================
// RAM 是统一内存，代码和数据放在一起。往已经取过指的地址写新指令后，
// ICache 必须看到新值，否则会执行旧指令。
//
// 这里在 RAM 里手工放两条指令：
//   addi a0, x0, imm   （0x00000513 | imm<<20）
//   jalr x0, 0(x1)     （0x00008067，即 ret）
// 先调用一次让 ICache 缓存该行，再改写立即数并重新调用，覆盖两条写路径：
//   - 写缺失（写不分配）：DCache 里没有这一行
//   - 写命中：先读进 DCache 再改写，行内数据要同步更新
//
// 两个约束：
//   1. 每次调用都展开成独立的调用点。分支预测器的 BTB 一旦学会某个 jalr 的
//      目标，就会在 store 完成之前推测取指，那是自修改代码固有的前端窗口，
//      需要 fence.i 刷新前端才能解决（本核心把 fence.i 当空操作）。
//      展开后每个调用点只执行一次，取指一定发生在 store 完成之后，
//      测的就是两个 Cache 之间的一致性本身。
//   2. 改写后插入 fence.i：Spike 靠它刷新自己的取指缓存；RTL 侧它是空操作，
//      取指能看到新指令完全靠 DCache 的写侦听。
// ==============================================================================

#include <stdint.h>
#include "simlib.h"

static volatile uint32_t code0[4] __attribute__((aligned(16)));
static volatile uint32_t code1[4] __attribute__((aligned(16)));
static volatile uint32_t code2[4] __attribute__((aligned(16)));
static volatile uint32_t code3[4] __attribute__((aligned(16)));

typedef int (*fn_t)(void);

static uint32_t li_a0(uint32_t imm) {
    return 0x00000513u | (imm << 20);
}

/* 工具链按 rv32im_zicsr 汇编，不认 fence.i 助记符，直接放指令字 */
#define FENCE_I() __asm__ volatile (".word 0x0000100f" ::: "memory")

/* 写缺失路径：填好代码 -> 调用（进 ICache）-> 改写 -> 再调用 */
#define CASE_WRITE_MISS(buf, first, second)                     \
    do {                                                        \
        buf[0] = li_a0(first);                                  \
        buf[1] = 0x00008067u;                                   \
        fn_t f = (fn_t)(uintptr_t)buf;                          \
        CHECK(f() == (int)(first));                             \
        buf[0] = li_a0(second);                                 \
        FENCE_I();                                              \
        CHECK(f() == (int)(second));                            \
    } while (0)

/* 写命中路径：改写前先把数据行读进 DCache */
#define CASE_WRITE_HIT(buf, first, second)                      \
    do {                                                        \
        buf[0] = li_a0(first);                                  \
        buf[1] = 0x00008067u;                                   \
        fn_t f = (fn_t)(uintptr_t)buf;                          \
        CHECK(f() == (int)(first));                             \
        CHECK(buf[0] == li_a0(first));                          \
        buf[0] = li_a0(second);                                 \
        FENCE_I();                                              \
        CHECK(f() == (int)(second));                            \
        CHECK(buf[0] == li_a0(second));                         \
    } while (0)

int main(void) {
    CASE_WRITE_MISS(code0, 5, 7);
    CASE_WRITE_HIT(code1, 11, 13);
    CASE_WRITE_MISS(code2, 21, 23);
    CASE_WRITE_HIT(code3, 31, 33);

    sim_puts("mem_05_smc ok\n");
    return 0;
}
