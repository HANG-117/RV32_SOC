/* RT-Thread Nano 统一内存链接脚本（RAM: 0x8000_0000, 256 MB） */
OUTPUT_ARCH("riscv")
ENTRY(_start)

__STACKSIZE__ = 0x8000;   /* 32 KB 中断/启动栈 */
__HEAPSIZE__  = 0x100000; /* 1 MB 内核动态堆 */

MEMORY
{
    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 256M
}

SECTIONS
{
    .text.init : {
        KEEP(*(.text.init))
    } > RAM

    .text : ALIGN(4) {
        *(.text.entry)
        *(.text .text.*)
    } > RAM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.* .srodata .srodata.*)

        . = ALIGN(4);
        __fsymtab_start = .;
        KEEP(*(FSymTab))
        __fsymtab_end = .;

        . = ALIGN(4);
        __vsymtab_start = .;
        KEEP(*(VSymTab))
        __vsymtab_end = .;

        . = ALIGN(4);
        __rt_init_start = .;
        KEEP(*(SORT(.rti_fn*)))
        __rt_init_end = .;
        . = ALIGN(4);
    } > RAM

    .data : ALIGN(4) {
        __data_start__ = .;
        *(.data .data.* .sdata .sdata.*)
        . = ALIGN(4);
        __data_end__ = .;
    } > RAM
    __data_load_start__ = LOADADDR(.data);
    __data_load_end__   = LOADADDR(.data) + SIZEOF(.data);

    PROVIDE(__global_pointer$ = __data_start__ + 0x800);

    .bss (NOLOAD) : ALIGN(8) {
        __bss_start__ = .;
        *(.bss .bss.* .sbss .sbss.* COMMON)
        . = ALIGN(8);
        tohost = .;
        . += 8;
        fromhost = .;
        . += 8;
        __bss_end__ = .;
    } > RAM

    __heap_start__ = ALIGN(16);
    __heap_end__   = __heap_start__ + __HEAPSIZE__;

    .stack __heap_end__ (NOLOAD) : ALIGN(16) {
        __stack_bottom__ = .;
        . += __STACKSIZE__;
        __stack_top__ = .;
    } > RAM

    __bss_size__ = __bss_end__ - __bss_start__;
    _end = __heap_start__;
}
