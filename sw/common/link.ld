/* 所有裸机测试共用的链接脚本 */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 256M
}

STACK_SIZE = 64K;

SECTIONS
{
    .text : {
        KEEP(*(.text.init))
        *(.text .text.*)
    } > RAM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.* .srodata .srodata.*)
    } > RAM

    .data : ALIGN(4) {
        __global_pointer$ = . + 0x800;
        *(.data .data.* .sdata .sdata.*)
    } > RAM

    .bss (NOLOAD) : ALIGN(8) {
        __bss_start = .;
        *(.sbss .sbss.* .bss .bss.* COMMON)
        . = ALIGN(8);
        /* 供 Spike libfesvr 静默识别，程序不读写 */
        tohost = .;
        . += 8;
        fromhost = .;
        . += 8;
        __bss_end = .;
    } > RAM

    /* 堆从 bss 结束开始，栈在 RAM 顶端向下生长 */
    __heap_start = ALIGN(16);
    __stack_top  = ORIGIN(RAM) + LENGTH(RAM);
    __heap_end   = __stack_top - STACK_SIZE;
}
