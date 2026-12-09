# CSR 定向测试

覆盖 `mscratch` 读写、相邻 CSR 旁路、`csrrw/csrrs/csrrc/csrrwi/csrci`、`ecall/mret`、非法 CSR 与非法指令 `mtval`、`mstatus` 状态栈、CLINT 定时器中断及流水线前递路径。
通过 `make test` 或 `make run TEST=csr_07_clint_timer_irq` 运行。
