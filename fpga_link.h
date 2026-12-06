#ifndef FPGA_LINK_H
#define FPGA_LINK_H

#include <stdint.h>

#define FPGA_STATUS_ANNEAL_DONE  (1u << 0)
#define FPGA_STATUS_ENERGY_VALID (1u << 1)
#define FPGA_STATUS_ENERGY_BUSY  (1u << 2)

#define FPGA_COUPLING_BYTES 4160u

void fpga_write_coupling(uint16_t addr13, int8_t data);

void fpga_write_image(const uint8_t *buf, uint16_t len);

void fpga_start_anneal(void);

uint8_t fpga_read_status(void);

int fpga_result_ready(void);

uint64_t fpga_read_result(void);

int32_t fpga_read_energy(void);
#endif
