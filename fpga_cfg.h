#ifndef FPGA_CFG_H
#define FPGA_CFG_H

#include <stdint.h>

typedef enum {
    FPGA_CFG_OK        = 0,
    FPGA_CFG_NO_PG     = 1,
    FPGA_CFG_NO_INITN  = 2,
    FPGA_CFG_NO_DONE   = 3
} fpga_cfg_status_t;

void fpga_cfg_init(void);

fpga_cfg_status_t fpga_cfg_bringup(void);

int fpga_cfg_done(void);
#endif
