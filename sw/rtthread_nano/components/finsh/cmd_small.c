/*
 * Small RT-Thread 3.1.5 MSH command subset for the MyCPU Nano port.
 *
 * The command bodies follow the official FinSH implementations while keeping
 * the full cmd.c object-list command set out of the image.
 */

#include <rtthread.h>
#include <finsh.h>

long version(void)
{
    rt_show_version();

    return 0;
}
MSH_CMD_EXPORT(version, show RT-Thread version information);

#ifdef RT_USING_HEAP
int cmd_free(int argc, char **argv)
{
    extern void list_mem(void);

    (void)argc;
    (void)argv;
    list_mem();

    return 0;
}
MSH_CMD_EXPORT_ALIAS(cmd_free, free, Show the memory usage in the system.);
#endif
