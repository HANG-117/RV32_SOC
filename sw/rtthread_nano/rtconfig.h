/* RT-Thread Nano 3.1.5 configuration for rv32_soc (RV32IM_Zicsr) */
#ifndef __RTTHREAD_CFG_H__
#define __RTTHREAD_CFG_H__

#define RT_THREAD_PRIORITY_MAX       8
#define RT_TICK_PER_SECOND           1000
#define RT_ALIGN_SIZE                4
#define RT_NAME_MAX                  8

#define RT_USING_COMPONENTS_INIT
#define RT_USING_USER_MAIN
#define RT_MAIN_THREAD_PRIORITY      2
#define RT_MAIN_THREAD_STACK_SIZE    2048

#define RT_DEBUG_INIT                0

#define RT_USING_SEMAPHORE
#define RT_USING_MUTEX
#define RT_USING_MAILBOX

#define RT_USING_HEAP
#define RT_USING_SMALL_MEM
#define RT_MEM_STATS

#define RT_USING_CONSOLE
#define RT_CONSOLEBUF_SIZE           128

#ifdef RTTHREAD_APP_COREMARK
#define RT_USING_FINSH
#define FINSH_USING_MSH
#define FINSH_USING_MSH_ONLY
#define FINSH_USING_MSH_DEFAULT
#define FINSH_USING_SYMTAB
#define FINSH_USING_DESCRIPTION
#define FINSH_USING_HISTORY

#define FINSH_THREAD_NAME            "tshell"
#define FINSH_THREAD_PRIORITY        5
#define FINSH_THREAD_STACK_SIZE      8192
#define FINSH_CMD_SIZE               96
#define FINSH_ARG_MAX                8
#define FINSH_HISTORY_LINES          5
#endif

#endif
