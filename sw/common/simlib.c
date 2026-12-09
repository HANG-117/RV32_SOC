#include "simlib.h"

void sim_putc(char c) {
    while (REG32(UART_STATUS) & UART_STATUS_TX_BUSY) { }
    REG32(UART_TXDATA) = (uint8_t)c;
}

void sim_puts(const char *s) {
    while (*s) sim_putc(*s++);
}

void sim_put_hex(uint32_t v) {
    sim_puts("0x");
    for (int i = 7; i >= 0; i--) sim_putc("0123456789abcdef"[(v >> (i * 4)) & 0xf]);
}

void sim_put_dec(int32_t v) {
    char buf[12];
    int  n = 0;
    uint32_t u = v < 0 ? (uint32_t)(-(v + 1)) + 1u : (uint32_t)v;
    if (v < 0) sim_putc('-');
    do { buf[n++] = (char)('0' + u % 10u); u /= 10u; } while (u);
    while (n) sim_putc(buf[--n]);
}
