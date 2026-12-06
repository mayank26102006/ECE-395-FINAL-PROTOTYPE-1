#ifndef MRAM_H
#define MRAM_H

#include <stdint.h>
#include <stddef.h>

#define MRAM_CMD_WREN   0x06u
#define MRAM_CMD_WRDI   0x04u
#define MRAM_CMD_RDSR   0x05u
#define MRAM_CMD_WRSR   0x01u
#define MRAM_CMD_READ   0x03u
#define MRAM_CMD_WRITE  0x02u
#define MRAM_CMD_SLEEP  0xB9u
#define MRAM_CMD_WAKE   0xABu

#define MRAM_SR_SRWD    (1u << 7)
#define MRAM_SR_BP1     (1u << 3)
#define MRAM_SR_BP0     (1u << 2)
#define MRAM_SR_WEL     (1u << 1)

#define MRAM_SIZE_BYTES 524288u

void    mram_write_enable(void);
void    mram_write_disable(void);
uint8_t mram_read_status(void);
void    mram_write_status(uint8_t sr);

void mram_read(uint32_t addr, uint8_t *buf, size_t len);

void mram_write(uint32_t addr, const uint8_t *buf, size_t len);

void mram_write_protected(uint32_t addr, const uint8_t *buf, size_t len);

int mram_selftest(void);
#endif
