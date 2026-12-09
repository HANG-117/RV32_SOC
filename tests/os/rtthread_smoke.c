/* RT-Thread Nano 冒烟测试：动态堆、多线程抢占、信号量、邮箱与 CLINT Tick 延时 */
#include <rtthread.h>
#include "board.h"

#define SMOKE_ROUNDS 5u

extern volatile rt_uint32_t g_rtthread_irq_ticks;

static struct rt_semaphore smoke_sem;
static struct rt_mailbox   smoke_mb;
static rt_ubase_t          smoke_mb_pool[4];
static volatile rt_uint32_t received_sum;

static int heap_smoke_check(void) {
    rt_uint8_t *buf = (rt_uint8_t *)rt_malloc(64);
    if (buf == RT_NULL) return 0;

    for (rt_size_t i = 0; i < 64; i++)
        buf[i] = (rt_uint8_t)(0x40u + i);

    for (rt_size_t i = 0; i < 64; i++) {
        if (buf[i] != (rt_uint8_t)(0x40u + i)) {
            rt_free(buf);
            return 0;
        }
    }
    rt_free(buf);
    return 1;
}

static void producer_entry(void *parameter) {
    (void)parameter;
    for (rt_uint32_t i = 1; i <= SMOKE_ROUNDS; i++) {
        if (rt_mb_send(&smoke_mb, (rt_ubase_t)(i * 10u)) != RT_EOK)
            soc_sim_exit(2);
        rt_sem_release(&smoke_sem);
        rt_thread_mdelay(2);
    }
}

static void consumer_entry(void *parameter) {
    (void)parameter;
    for (rt_uint32_t i = 1; i <= SMOKE_ROUNDS; i++) {
        rt_ubase_t msg = 0;
        if (rt_sem_take(&smoke_sem, RT_WAITING_FOREVER) != RT_EOK)
            soc_sim_exit(3);
        if (rt_mb_recv(&smoke_mb, &msg, 0) != RT_EOK || msg != i * 10u)
            soc_sim_exit(4);
        received_sum += (rt_uint32_t)msg;
        rt_thread_mdelay(1);
    }

    if (received_sum != 150u || g_rtthread_irq_ticks == 0u) {
        rt_kprintf("[rtthread_smoke] FAIL sum=%u ticks=%u\n",
                   received_sum, g_rtthread_irq_ticks);
        soc_sim_exit(5);
    }

    rt_kprintf("[rtthread_smoke] PASS rounds=%u sum=%u irq_ticks=%u\n",
               SMOKE_ROUNDS, received_sum, g_rtthread_irq_ticks);
    soc_sim_exit(0);
}

int main(void) {
    rt_kprintf("[rtthread_smoke] booting RT-Thread Nano...\n");

    if (!heap_smoke_check()) {
        rt_kprintf("[rtthread_smoke] heap check failed\n");
        soc_sim_exit(1);
    }

    rt_sem_init(&smoke_sem, "sem", 0, RT_IPC_FLAG_FIFO);
    rt_mb_init(&smoke_mb, "mb", smoke_mb_pool,
               sizeof(smoke_mb_pool) / sizeof(smoke_mb_pool[0]),
               RT_IPC_FLAG_FIFO);

    rt_thread_t prod = rt_thread_create("prod", producer_entry, RT_NULL, 1024, 4, 5);
    rt_thread_t cons = rt_thread_create("cons", consumer_entry, RT_NULL, 1024, 5, 5);
    if (prod == RT_NULL || cons == RT_NULL)
        soc_sim_exit(6);

    rt_thread_startup(prod);
    rt_thread_startup(cons);
    return 0;
}
