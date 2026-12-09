#include <rtthread.h>
#include "board.h"

static void uart_putc(char ch) {
    while (REG32(UART_STATUS) & UART_STATUS_TX_BUSY) { }
    REG32(UART_TXDATA) = (rt_uint32_t)(rt_uint8_t)ch;
}

void rt_hw_console_output(const char *str) {
    while (*str) {
        if (*str == '\n') uart_putc('\r');
        uart_putc(*str++);
    }
}

char rt_hw_console_getchar(void) {
    if (REG32(UART_STATUS) & UART_STATUS_RX_VALID) {
        return (char)(REG32(UART_RXDATA) & 0xffu);
    }
    return (char)-1;
}
