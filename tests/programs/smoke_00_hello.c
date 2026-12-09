/* 冒烟测试：验证启动代码、UART 输出和退出机制 */
#include "simlib.h"

int main(void) {
    sim_puts("hello from rv32_soc\n");
    CHECK(1 + 1 == 2);
    return 0;
}
