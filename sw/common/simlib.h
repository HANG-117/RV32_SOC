/* 裸机测试公共库：串口输出、退出 */
#ifndef SIMLIB_H
#define SIMLIB_H

#include <stdint.h>
#include "platform.h"

void sim_putc(char c);
void sim_puts(const char *s);
void sim_put_hex(uint32_t v);
void sim_put_dec(int32_t v);

/* 结束仿真：0 = PASS，其它 = FAIL */
__attribute__((noreturn)) void _exit(int code);

/* 断言失败时打印位置并以 FAIL 退出 */
#define CHECK(cond)                                                     \
    do {                                                                \
        if (!(cond)) {                                                  \
            sim_puts("CHECK FAILED: " #cond " @ " __FILE__ ":");        \
            sim_put_dec(__LINE__);                                      \
            sim_putc('\n');                                             \
            _exit(1);                                                   \
        }                                                               \
    } while (0)

#endif
