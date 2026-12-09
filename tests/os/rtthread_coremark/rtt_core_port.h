#ifndef RV32_SOC_RTT_CORE_PORT_H
#define RV32_SOC_RTT_CORE_PORT_H

#include "coremark.h"

void       coremark_port_reset(void);
void       coremark_port_set_ticks_per_second(CORE_TICKS tps);
CORE_TICKS coremark_port_get_elapsed_cpu_cycles(void);
ee_u32     coremark_port_is_validated(void);
ee_u32     coremark_port_has_error(void);

#endif
