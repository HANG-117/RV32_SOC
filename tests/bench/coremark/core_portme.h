#ifndef RV32_SOC_CORE_PORTME_H
#define RV32_SOC_CORE_PORTME_H

#include <stdint.h>

#ifndef HAS_FLOAT
#define HAS_FLOAT 0
#endif
#ifndef HAS_TIME_H
#define HAS_TIME_H 0
#endif
#ifndef USE_CLOCK
#define USE_CLOCK 0
#endif
#ifndef HAS_STDIO
#define HAS_STDIO 0
#endif
#ifndef HAS_PRINTF
#define HAS_PRINTF 0
#endif

typedef int16_t   ee_s16;
typedef uint16_t  ee_u16;
typedef int32_t   ee_s32;
typedef uint32_t  ee_u32;
typedef uint64_t  ee_u64;
typedef uint8_t   ee_u8;
typedef uintptr_t ee_ptr_int;
typedef uint32_t  ee_size_t;

typedef ee_u64    CORE_TICKS;
#define CORETIMETYPE ee_u64

#ifndef NULL
#define NULL ((void *)0)
#endif

#define align_mem(x)        ((void *)(4u + (((ee_ptr_int)(x) - 1u) & ~3u)))
#define SEED_METHOD         SEED_VOLATILE
#define MEM_METHOD          MEM_STATIC
#define MULTITHREAD         1
#define MAIN_HAS_NOARGC     1
#define MAIN_HAS_NORETURN   0
#define MAIN_RETURN_VAL     0
#define MAIN_RETURN_TYPE    int
#define MEM_LOCATION        "STATIC"
#define COMPILER_VERSION    "riscv64-unknown-elf-gcc"
#define COMPILER_FLAGS      "-march=rv32im_zicsr -mabi=ilp32 -O2"

typedef struct CORE_PORTABLE_S {
    ee_u8 portable_id;
} core_portable;

extern ee_u32 default_num_contexts;
void portable_init(core_portable *p, int *argc, char *argv[]);
void portable_fini(core_portable *p);
int  ee_printf(const char *fmt, ...);

#endif
