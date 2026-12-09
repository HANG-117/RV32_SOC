// 仿真 UART：TX 写到 stdout，RX 从 stdin 读取
#include "sim.h"

#include <deque>
#include <cstdio>
#include <poll.h>
#include <termios.h>
#include <unistd.h>

#include "svdpi.h"

namespace sim {

static std::deque<uint8_t> g_rx;
static bool                g_interactive = false;
static termios             g_saved_tio;

void uart_init(bool interactive) {
    // 交互模式（RT-Thread MSH）：终端改为逐字符输入、不回显
    g_interactive = interactive && isatty(STDIN_FILENO);
    if (g_interactive) {
        tcgetattr(STDIN_FILENO, &g_saved_tio);
        termios t = g_saved_tio;
        t.c_lflag &= ~(ICANON | ECHO);
        tcsetattr(STDIN_FILENO, TCSANOW, &t);
    }
}

void uart_poll_stdin() {
    if (!g_interactive) return;
    pollfd pfd{STDIN_FILENO, POLLIN, 0};
    while (poll(&pfd, 1, 0) > 0 && (pfd.revents & POLLIN)) {
        uint8_t ch;
        if (read(STDIN_FILENO, &ch, 1) != 1) break;
        g_rx.push_back(ch == '\n' ? '\r' : ch);
    }
}

void uart_shutdown() {
    if (g_interactive) tcsetattr(STDIN_FILENO, TCSANOW, &g_saved_tio);
    std::fflush(stdout);
}

}  // namespace sim

extern "C" void dpi_uart_putc(unsigned char ch) {
    std::fputc(ch, stdout);
    if (ch == '\n') std::fflush(stdout);
}

extern "C" svBit dpi_uart_rx_valid() {
    return !sim::g_rx.empty();
}

extern "C" int dpi_uart_rx_pop() {
    if (sim::g_rx.empty()) return -1;
    int ch = sim::g_rx.front();
    sim::g_rx.pop_front();
    return ch;
}
