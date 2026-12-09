/* RT-Thread + FinSH MSH + CoreMark 应用入口 */
#include <rtthread.h>
#include "board.h"
#include "rtt_core_port.h"
#include "finsh.h"

#define main coremark_main
#include "core_main.c"
#undef main

extern volatile ee_s32 seed1_volatile;
extern volatile ee_s32 seed2_volatile;
extern volatile ee_s32 seed3_volatile;
extern volatile ee_s32 seed4_volatile;
extern volatile ee_s32 seed5_volatile;

static int parse_u32(const char *s, rt_uint32_t *out) {
    rt_uint32_t v = 0;
    if (!s || !*s) return 0;
    for (; *s; s++) {
        if (*s < '0' || *s > '9') return 0;
        v = v * 10u + (rt_uint32_t)(*s - '0');
    }
    *out = v;
    return 1;
}

int coremark(int argc, char **argv) {
    rt_uint32_t iters = 10;
    if (argc >= 2 && !parse_u32(argv[1], &iters)) {
        rt_kprintf("usage: coremark [iterations]\n");
        return -RT_ERROR;
    }

    coremark_port_reset();
    seed1_volatile = 0x3415;
    seed2_volatile = 0x3415;
    seed3_volatile = 0x66;
    seed4_volatile = (ee_s32)iters;
    seed5_volatile = 0;
    default_num_contexts = 1;
    coremark_port_set_ticks_per_second(1);

    rt_kprintf("[rtthread_coremark] running %u iterations...\n", iters);
    coremark_main();

    CORE_TICKS cycles = coremark_port_get_elapsed_cpu_cycles();
    if (cycles > 0) {
        ee_u64 cm_mhz_x1000 = ((ee_u64)iters * 1000000000ULL) / cycles;
        rt_kprintf("CoreMark/MHz     : %u.%03u\n",
                   (unsigned)(cm_mhz_x1000 / 1000u),
                   (unsigned)(cm_mhz_x1000 % 1000u));
    }

    int pass = coremark_port_is_validated() && !coremark_port_has_error();
    rt_kprintf("[rtthread_coremark] %s\n", pass ? "PASS" : "FAIL");
    if (!pass) soc_sim_exit(1);
    return 0;
}
MSH_CMD_EXPORT(coremark, run CoreMark benchmark);

int sim_exit(int argc, char **argv) {
    rt_uint32_t code = 0;
    if (argc >= 2) (void)parse_u32(argv[1], &code);
    soc_sim_exit(code);
    return 0;
}
MSH_CMD_EXPORT_ALIAS(sim_exit, exit, exit simulation);

int main(void) {
    rt_kprintf("\nRT-Thread Nano MSH ready. Commands: coremark [N], exit\n");
    return 0;
}
