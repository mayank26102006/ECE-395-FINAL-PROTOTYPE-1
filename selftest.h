#ifndef SELFTEST_H
#define SELFTEST_H

#include <stdint.h>

#define ST_PG_1V1          1u
#define ST_MRAM_SR         2u
#define ST_MRAM_WREN       3u
#define ST_MRAM_WRDI       4u
#define ST_MRAM_DATA       5u
#define ST_MRAM_ADDR       6u
#define ST_DONE_CLEARS     7u
#define ST_INITN_ASSERTS   8u
#define ST_INITN_RELEASES  9u
#define ST_DONE_SETS      10u
#define ST_CONFIG_CLEAN   11u
#define ST_CONFIG_TIME    12u

#define ST_FIRST   1u
#define ST_LAST   12u

#define ST_GROUP_POWER   0u
#define ST_GROUP_MRAM    1u
#define ST_GROUP_FPGACTL 2u
#define ST_GROUP_FLASH   3u

typedef struct {
    uint16_t pass_mask;
    uint16_t run_mask;
    uint8_t  mram_sr_idle;
    uint8_t  mram_sr_wren;
    uint8_t  mram_sr_wrdi;
    uint8_t  mram_first_bad_index;
    uint8_t  mram_first_bad_got;
    uint8_t  mram_first_bad_want;
    uint32_t config_ms;
    uint32_t initn_glitches;
} selftest_result_t;

extern volatile selftest_result_t g_selftest;

void selftest_init(void);

void selftest_lamp_test(void);

void selftest_run(void);

void selftest_report_forever(void);

int selftest_passed(uint32_t step);

int selftest_group_passed(uint32_t group);

#endif
