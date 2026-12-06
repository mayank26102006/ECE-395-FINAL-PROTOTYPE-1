#include "mram.h"
#include "spi_master.h"

#define BUS SPI_BUS_MRAM

static void mram_send_addr(uint32_t addr)
{
    addr &= (MRAM_SIZE_BYTES - 1u);
    spi_transfer(BUS, (uint8_t)(addr >> 16));
    spi_transfer(BUS, (uint8_t)(addr >> 8));
    spi_transfer(BUS, (uint8_t)(addr));
}

void mram_write_enable(void)
{
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_WREN);
    spi_deselect(BUS);
}

void mram_write_disable(void)
{
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_WRDI);
    spi_deselect(BUS);
}

uint8_t mram_read_status(void)
{
    uint8_t sr;
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_RDSR);
    sr = spi_transfer(BUS, 0x00);
    spi_deselect(BUS);
    return sr;
}

void mram_write_status(uint8_t sr)
{
    mram_write_enable();
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_WRSR);
    spi_transfer(BUS, sr);
    spi_deselect(BUS);
}

void mram_read(uint32_t addr, uint8_t *buf, size_t len)
{
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_READ);
    mram_send_addr(addr);
    for (size_t i = 0; i < len; i++)
        buf[i] = spi_transfer(BUS, 0x00);
    spi_deselect(BUS);
}

void mram_write(uint32_t addr, const uint8_t *buf, size_t len)
{
    spi_select(BUS);
    spi_transfer(BUS, MRAM_CMD_WRITE);
    mram_send_addr(addr);
    for (size_t i = 0; i < len; i++)
        spi_transfer(BUS, buf[i]);
    spi_deselect(BUS);
}

void mram_write_protected(uint32_t addr, const uint8_t *buf, size_t len)
{
    mram_write_enable();
    mram_write(addr, buf, len);
    mram_write_disable();
}

int mram_selftest(void)
{
    uint8_t sr;

    sr = mram_read_status();
    if (sr & MRAM_SR_WEL)
        return 1;

    mram_write_enable();
    sr = mram_read_status();
    if (!(sr & MRAM_SR_WEL))
        return 2;

    mram_write_disable();
    sr = mram_read_status();
    if (sr & MRAM_SR_WEL)
        return 3;

    return 0;
}
