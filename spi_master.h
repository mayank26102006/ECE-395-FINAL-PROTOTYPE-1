#ifndef SPI_MASTER_H
#define SPI_MASTER_H

#include <stdint.h>

typedef enum {
    SPI_BUS_FPGA,
    SPI_BUS_MRAM
} spi_bus_t;

void spi_master_init(void);

void spi_select(spi_bus_t bus);
void spi_deselect(spi_bus_t bus);

uint8_t spi_transfer(spi_bus_t bus, uint8_t tx);
#endif
