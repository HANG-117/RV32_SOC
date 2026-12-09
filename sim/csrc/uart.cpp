// 仿真 UART：TX 写到 stdout，RX 从 stdin 或预设命令（+uart_cmd=）读取
#include "sim.h"

#include <cstdio>
#include <deque>
#include <poll.h>
#include <string>
#include <termios.h>
#include <unistd.h>

#include "svdpi.h"

namespace sim {

static std::deque<uint8_t> g_rx;
static bool                g_interactive = false;
static termios             g_saved_tio;

static std::string         g_pending_cmds;
static std::string         g_tx_tail;

static void feed_next_cmd_line() {
    if (g_pending_cmds.empty()) return;
    size_t pos = g_pending_cmds.find(';');
    std::string line = (pos == std::string::npos)
                     ? g_pending_cmds
                     : g_pending_cmds.substr(0, pos);
    if (pos == std::string::npos)
        g_pending_cmds.clear();
    else
        g_pending_cmds.erase(0, pos + 1);

    for (char c : line) g_rx.push_back(static_cast<uint8_t>(c));
    g_rx.push_back('\r');
}

void uart_init(bool interactive, const std::string& inject_cmd) {
    g_pending_cmds = inject_cmd;
    g_tx_tail.clear();
    g_interactive = interactive && isatty(STDIN_FILENO);
    if (g_interactive) {
        tcgetattr(STDIN_FILENO, &g_saved_tio);
        termios t = g_saved_tio;
        t.c_lflag &= ~(ICANON | ECHO);
        tcsetattr(STDIN_FILENO, TCSANOW, &t);
    }
}

void uart_on_tx(uint8_t ch) {
    std::fputc(ch, stdout);
    if (ch == '\n') std::fflush(stdout);

    if (!g_pending_cmds.empty()) {
        g_tx_tail.push_back(static_cast<char>(ch));
        if (g_tx_tail.size() > 32)
            g_tx_tail.erase(0, g_tx_tail.size() - 32);

        auto ends_with = [&](const char* suffix) {
            size_t n = std::strlen(suffix);
            return g_tx_tail.size() >= n &&
                   g_tx_tail.compare(g_tx_tail.size() - n, n, suffix) == 0;
        };
        if (g_rx.empty() && (ends_with("msh >") || ends_with("team id: "))) {
            feed_next_cmd_line();
            g_tx_tail.clear();
        }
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
    sim::uart_on_tx(ch);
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
