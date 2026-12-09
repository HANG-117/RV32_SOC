#include <rtthread.h>
#include "board.h"
#include "rtt_core_port.h"

#ifndef RTTHREAD_COREMARK_ITERATIONS
#define RTTHREAD_COREMARK_ITERATIONS 10
#endif

volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
volatile ee_s32 seed4_volatile = RTTHREAD_COREMARK_ITERATIONS;
volatile ee_s32 seed5_volatile = 0;

ee_u32 default_num_contexts = 1;

static CORE_TICKS g_start_ticks;
static CORE_TICKS g_stop_ticks;
static CORE_TICKS g_start_cycles;
static CORE_TICKS g_stop_cycles;
static CORE_TICKS g_tps = 1;
static ee_u32     g_validated;
static ee_u32     g_error;

static CORE_TICKS read_time64(void) {
    ee_u32 hi0, lo, hi1;
    do {
        __asm__ volatile ("csrr %0, timeh" : "=r"(hi0));
        __asm__ volatile ("csrr %0, time"  : "=r"(lo));
        __asm__ volatile ("csrr %0, timeh" : "=r"(hi1));
    } while (hi0 != hi1);
    return ((CORE_TICKS)hi1 << 32) | lo;
}

static CORE_TICKS read_mcycle64(void) {
    ee_u32 hi0, lo, hi1;
    do {
        __asm__ volatile ("csrr %0, mcycleh" : "=r"(hi0));
        __asm__ volatile ("csrr %0, mcycle"  : "=r"(lo));
        __asm__ volatile ("csrr %0, mcycleh" : "=r"(hi1));
    } while (hi0 != hi1);
    return ((CORE_TICKS)hi1 << 32) | lo;
}

static int text_contains(const char *text, const char *needle) {
    if (!text || !needle || !*needle) return 0;
    for (; *text; text++) {
        const char *l = text, *r = needle;
        while (*l && *r && *l == *r) { l++; r++; }
        if (!*r) return 1;
    }
    return 0;
}

void coremark_port_reset(void) {
    g_start_ticks = g_stop_ticks = 0;
    g_start_cycles = g_stop_cycles = 0;
    g_validated = g_error = 0;
}

void coremark_port_set_ticks_per_second(CORE_TICKS tps) {
    g_tps = tps ? tps : 1;
}

CORE_TICKS coremark_port_get_elapsed_cpu_cycles(void) {
    return g_stop_cycles - g_start_cycles;
}

ee_u32 coremark_port_is_validated(void) { return g_validated; }
ee_u32 coremark_port_has_error(void)    { return g_error; }

void start_time(void) {
    g_start_ticks  = read_time64();
    g_start_cycles = read_mcycle64();
}

void stop_time(void) {
    g_stop_cycles = read_mcycle64();
    g_stop_ticks  = read_time64();
}

CORE_TICKS get_time(void) { return g_stop_ticks - g_start_ticks; }
secs_ret time_in_secs(CORE_TICKS ticks) { return (secs_ret)(ticks / g_tps); }

void portable_init(core_portable *p, int *argc, char *argv[]) {
    (void)argc;
    (void)argv;
    if (p) p->portable_id = 1;
}

void portable_fini(core_portable *p) {
    if (p) p->portable_id = 0;
}

int ee_printf(const char *fmt, ...) {
    char buf[192];
    va_list args;

    if (text_contains(fmt, "Correct operation validated"))
        g_validated = 1;
    if (text_contains(fmt, "Errors detected") || text_contains(fmt, "ERROR!"))
        g_error = 1;

    va_start(args, fmt);
    rt_vsnprintf(buf, sizeof(buf), fmt, args);
    va_end(args);
    rt_kprintf("%s", buf);
    return 0;
}
