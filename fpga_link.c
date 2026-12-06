#include "fpga_link.h"
#include "spi_master.h"

#define CMD_WRITE       0x01u
#define CMD_START       0x02u
#define CMD_STATUS      0x03u
#define CMD_READ_RESULT 0x04u
#define CMD_READ_ENERGY 0x05u

#define BUS SPI_BUS_FPGA

void fpga_write_coupling(uint16_t addr13, int8_t data)
{
    spi_select(BUS);
    spi_transfer(BUS, CMD_WRITE);
    spi_transfer(BUS, (uint8_t)((addr13 >> 8) & 0x1Fu));
    spi_transfer(BUS, (uint8_t)(addr13 & 0xFFu));
    spi_transfer(BUS, (uint8_t)data);
    spi_deselect(BUS);
}

void fpga_write_image(const uint8_t *buf, uint16_t len)
{
    for (uint16_t i = 0u; i < len; i++) {
        fpga_write_coupling(i, (int8_t)buf[i]);
    }
}

void fpga_start_anneal(void)
{
    spi_select(BUS);
    spi_transfer(BUS, CMD_START);
    spi_deselect(BUS);
}

uint8_t fpga_read_status(void)
{
    spi_select(BUS);
    spi_transfer(BUS, CMD_STATUS);
    uint8_t s = spi_transfer(BUS, 0x00u);
    spi_deselect(BUS);
    return s;
}

int fpga_result_ready(void)
{
    return (fpga_read_status() & FPGA_STATUS_ENERGY_VALID) != 0u;
}

uint64_t fpga_read_result(void)
{
    uint64_t spins = 0u;
    spi_select(BUS);
    spi_transfer(BUS, CMD_READ_RESULT);
    for (unsigned i = 0u; i < 8u; i++) {
        uint64_t b = spi_transfer(BUS, 0x00u);
        spins |= b << (8u * i);
    }
    spi_deselect(BUS);
    return spins;
}

int32_t fpga_read_energy(void)
{
    uint32_t raw = 0u;
    spi_select(BUS);
    spi_transfer(BUS, CMD_READ_ENERGY);
    for (unsigned i = 0u; i < 4u; i++) {
        raw |= (uint32_t)spi_transfer(BUS, 0x00u) << (8u * i);
    }
    spi_deselect(BUS);
    return (int32_t)raw;
}
