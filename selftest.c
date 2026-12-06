#include "stm32f1xx.h"
#include "board.h"
#include "mram.h"
#include "spi_master.h"
#include "selftest.h"

#define D1_PORT GPIOA
#define D1_PIN   0u
#define D6_PORT GPIOB
#define D6_PIN   8u
#define D3_PORT GPIOB
#define D3_PIN   4u
#define D4_PORT GPIOB
#define D4_PIN  10u
#define D5_PORT GPIOA
#define D5_PIN   3u

#define LED_D1 0u
#define LED_D6 1u
#define LED_D3 2u
#define LED_D4 3u
#define LED_D5 4u
#define LED_COUNT 5u

#define PG_TIMEOUT_MS      100u
#define PROGN_LOW_MS         1u
#define INITN_RELEASE_MS   100u
#define DONE_TIMEOUT_MS   5000u
#define CONFIG_MS_MAX     3000u

#define MRAM_SCRATCH_A 0x0007FF00u
#define MRAM_SCRATCH_B 0x0007FF80u
#define MRAM_PATTERN_LEN 8u

volatile selftest_result_t g_selftest;

static GPIO_TypeDef *led_gpio(uint32_t idx)
{
    switch (idx) {
        case LED_D1: return D1_PORT;
        case LED_D6: return D6_PORT;
        case LED_D3: return D3_PORT;
        case LED_D4: return D4_PORT;
        default:     return D5_PORT;
    }
}

static const uint32_t led_pin[LED_COUNT] = {
    D1_PIN, D6_PIN, D3_PIN, D4_PIN, D5_PIN
};

static const uint8_t pattern[MRAM_PATTERN_LEN] = {
    0x00u, 0xFFu, 0x55u, 0xAAu, 0x01u, 0x02u, 0x04u, 0x80u
};

static void led(uint32_t idx, int on)
{
    if (on) {
        led_gpio(idx)->BSRR = (1u << led_pin[idx]);
    } else {
        led_gpio(idx)->BRR = (1u << led_pin[idx]);
    }
}

static void led_all(int on)
{
    for (uint32_t i = 0u; i < LED_COUNT; i++) {
        led(i, on);
    }
}

static void led_code(uint32_t value)
{
    led(LED_D6, (int)(value & 1u));
    led(LED_D3, (int)((value >> 1) & 1u));
    led(LED_D4, (int)((value >> 2) & 1u));
    led(LED_D5, (int)((value >> 3) & 1u));
}

static int pin_high(GPIO_TypeDef *port, uint32_t pin)
{
    return (port->IDR & (1u << pin)) ? 1 : 0;
}

static int wait_pin(GPIO_TypeDef *port, uint32_t pin, int want, uint32_t ms)
{
    for (uint32_t i = 0u; i <= ms; i++) {
        if (pin_high(port, pin) == want) {
            return 0;
        }
        board_delay_ms(1u);
    }
    return -1;
}

static void tick_start(void)
{
    SysTick->LOAD = (HCLK_HZ / 1000u) - 1u;
    SysTick->VAL  = 0u;
    SysTick->CTRL = SysTick_CTRL_CLKSOURCE_Msk | SysTick_CTRL_ENABLE_Msk;
    (void)SysTick->CTRL;
}

static void tick_stop(void)
{
    SysTick->CTRL = 0u;
}

static uint32_t tick_poll(uint32_t *ms)
{
    if (SysTick->CTRL & SysTick_CTRL_COUNTFLAG_Msk) {
        (*ms)++;
    }
    return *ms;
}

static void record(uint32_t step, int ok)
{
    g_selftest.run_mask |= (uint16_t)(1u << step);
    if (ok) {
        g_selftest.pass_mask |= (uint16_t)(1u << step);
    }
}

int selftest_passed(uint32_t step)
{
    return (g_selftest.pass_mask & (1u << step)) ? 1 : 0;
}

static int group_range(uint32_t group, uint32_t *lo, uint32_t *hi)
{
    switch (group) {
        case ST_GROUP_POWER:   *lo = ST_PG_1V1;      *hi = ST_PG_1V1;      return 1;
        case ST_GROUP_MRAM:    *lo = ST_MRAM_SR;     *hi = ST_MRAM_ADDR;   return 1;
        case ST_GROUP_FPGACTL: *lo = ST_DONE_CLEARS; *hi = ST_INITN_RELEASES; return 1;
        case ST_GROUP_FLASH:   *lo = ST_DONE_SETS;   *hi = ST_CONFIG_TIME; return 1;
        default: return 0;
    }
}

int selftest_group_passed(uint32_t group)
{
    uint32_t lo, hi;

    if (!group_range(group, &lo, &hi)) {
        return 0;
    }
    for (uint32_t s = lo; s <= hi; s++) {
        if (!selftest_passed(s)) {
            return 0;
        }
    }
    return 1;
}

void selftest_init(void)
{
    RCC->APB2ENR |= RCC_APB2ENR_IOPAEN | RCC_APB2ENR_IOPBEN | RCC_APB2ENR_AFIOEN;

    AFIO->MAPR = (AFIO->MAPR & ~AFIO_MAPR_SWJ_CFG_Msk) | AFIO_MAPR_SWJ_CFG_JTAGDISABLE;

    for (uint32_t i = 0u; i < LED_COUNT; i++) {
        led(i, 0);
        board_gpio_config(led_gpio(i), led_pin[i], GPIO_OUT_PP_50MHZ);
    }

    FPGA_PROGN_PORT->BSRR = (1u << FPGA_PROGN_PIN);
    board_gpio_config(FPGA_PROGN_PORT, FPGA_PROGN_PIN, GPIO_OUT_OD_50MHZ);

    FPGA_CLKEN_PORT->BSRR = (1u << FPGA_CLKEN_PIN);
    board_gpio_config(FPGA_CLKEN_PORT, FPGA_CLKEN_PIN, GPIO_OUT_PP_50MHZ);

    board_gpio_config(FPGA_INITN_PORT, FPGA_INITN_PIN, GPIO_IN_FLOATING);
    board_gpio_config(FPGA_DONE_PORT,  FPGA_DONE_PIN,  GPIO_IN_FLOATING);
    board_gpio_config(PG_1V1_PORT,     PG_1V1_PIN,     GPIO_IN_FLOATING);

    g_selftest.pass_mask = 0u;
    g_selftest.run_mask  = 0u;
}

void selftest_lamp_test(void)
{
    for (uint32_t pass = 0u; pass < 2u; pass++) {
        for (uint32_t i = 0u; i < LED_COUNT; i++) {
            led_all(0);
            led(i, 1);
            board_delay_ms(350u);
        }
    }
    led_all(0);
    board_delay_ms(300u);
    led_all(1);
    board_delay_ms(700u);
    led_all(0);
    board_delay_ms(700u);
}

static void test_power(void)
{
    record(ST_PG_1V1, wait_pin(PG_1V1_PORT, PG_1V1_PIN, 1, PG_TIMEOUT_MS) == 0);
}

static void test_mram(void)
{
    uint8_t saved_a[MRAM_PATTERN_LEN];
    uint8_t saved_b;
    uint8_t got[MRAM_PATTERN_LEN];
    uint8_t sr;
    int ok;

    sr = mram_read_status();
    g_selftest.mram_sr_idle = sr;
    record(ST_MRAM_SR, (sr != 0xFFu) && ((sr & MRAM_SR_WEL) == 0u));

    mram_write_enable();
    sr = mram_read_status();
    g_selftest.mram_sr_wren = sr;
    record(ST_MRAM_WREN, (sr & MRAM_SR_WEL) != 0u);

    mram_write_disable();
    sr = mram_read_status();
    g_selftest.mram_sr_wrdi = sr;
    record(ST_MRAM_WRDI, (sr & MRAM_SR_WEL) == 0u);

    if (!selftest_passed(ST_MRAM_WREN) || !selftest_passed(ST_MRAM_WRDI)) {
        record(ST_MRAM_DATA, 0);
        record(ST_MRAM_ADDR, 0);
        return;
    }

    mram_read(MRAM_SCRATCH_A, saved_a, MRAM_PATTERN_LEN);
    mram_read(MRAM_SCRATCH_B, &saved_b, 1u);

    mram_write_protected(MRAM_SCRATCH_A, pattern, MRAM_PATTERN_LEN);
    mram_read(MRAM_SCRATCH_A, got, MRAM_PATTERN_LEN);

    ok = 1;
    for (uint32_t i = 0u; i < MRAM_PATTERN_LEN; i++) {
        if (got[i] != pattern[i]) {
            if (ok) {
                g_selftest.mram_first_bad_index = (uint8_t)i;
                g_selftest.mram_first_bad_got   = got[i];
                g_selftest.mram_first_bad_want  = pattern[i];
            }
            ok = 0;
        }
    }
    record(ST_MRAM_DATA, ok);

    {
        uint8_t marker = 0x3Cu;
        uint8_t back_a;
        uint8_t back_b;

        mram_write_protected(MRAM_SCRATCH_B, &marker, 1u);
        mram_read(MRAM_SCRATCH_A, &back_a, 1u);
        mram_read(MRAM_SCRATCH_B, &back_b, 1u);
        record(ST_MRAM_ADDR, (back_b == marker) && (back_a == pattern[0]));
    }

    mram_write_protected(MRAM_SCRATCH_A, saved_a, MRAM_PATTERN_LEN);
    mram_write_protected(MRAM_SCRATCH_B, &saved_b, 1u);
}

static void test_fpga_config(void)
{
    uint32_t ms = 0u;
    uint32_t glitches = 0u;
    int done_cleared;
    int initn_asserted;
    int done_set = 0;

    FPGA_PROGN_PORT->BRR = (1u << FPGA_PROGN_PIN);
    board_delay_ms(PROGN_LOW_MS);
    initn_asserted = !pin_high(FPGA_INITN_PORT, FPGA_INITN_PIN);
    done_cleared   = !pin_high(FPGA_DONE_PORT, FPGA_DONE_PIN);
    FPGA_PROGN_PORT->BSRR = (1u << FPGA_PROGN_PIN);

    record(ST_DONE_CLEARS, done_cleared);
    record(ST_INITN_ASSERTS, initn_asserted);

    if (!initn_asserted) {
        record(ST_INITN_RELEASES, 0);
        record(ST_DONE_SETS, 0);
        record(ST_CONFIG_CLEAN, 0);
        record(ST_CONFIG_TIME, 0);
        return;
    }

    if (wait_pin(FPGA_INITN_PORT, FPGA_INITN_PIN, 1, INITN_RELEASE_MS) != 0) {
        record(ST_INITN_RELEASES, 0);
        record(ST_DONE_SETS, 0);
        record(ST_CONFIG_CLEAN, 0);
        record(ST_CONFIG_TIME, 0);
        return;
    }
    record(ST_INITN_RELEASES, 1);

    tick_start();
    while (tick_poll(&ms) < DONE_TIMEOUT_MS) {
        if (pin_high(FPGA_DONE_PORT, FPGA_DONE_PIN)) {
            done_set = 1;
            break;
        }
        if (!pin_high(FPGA_INITN_PORT, FPGA_INITN_PIN)) {
            glitches++;
            while (!pin_high(FPGA_INITN_PORT, FPGA_INITN_PIN) &&
                   (tick_poll(&ms) < DONE_TIMEOUT_MS)) {
            }
        }
    }
    tick_stop();

    g_selftest.config_ms      = ms;
    g_selftest.initn_glitches = glitches;

    record(ST_DONE_SETS, done_set);
    record(ST_CONFIG_CLEAN, glitches == 0u);
    record(ST_CONFIG_TIME, done_set && (ms <= CONFIG_MS_MAX));
}

void selftest_run(void)
{
    test_power();
    test_mram();
    test_fpga_config();
}

static void show_summary(uint32_t repeats)
{
    int all_ok = 1;

    for (uint32_t g = 0u; g < 4u; g++) {
        if (!selftest_group_passed(g)) {
            all_ok = 0;
        }
    }

    for (uint32_t r = 0u; r < repeats; r++) {
        led(LED_D6, selftest_group_passed(ST_GROUP_POWER));
        led(LED_D3, selftest_group_passed(ST_GROUP_MRAM));
        led(LED_D4, selftest_group_passed(ST_GROUP_FPGACTL));
        led(LED_D5, selftest_group_passed(ST_GROUP_FLASH));

        if (all_ok) {
            led(LED_D1, 1);
            board_delay_ms(500u);
        } else {
            led(LED_D1, 1);
            board_delay_ms(120u);
            led(LED_D1, 0);
            board_delay_ms(380u);
        }
    }
    led_all(0);
    board_delay_ms(600u);
}

static void show_detail(void)
{
    for (uint32_t s = ST_FIRST; s <= ST_LAST; s++) {
        led_code(s);
        led(LED_D1, selftest_passed(s));
        board_delay_ms(1400u);
        led_all(0);
        board_delay_ms(400u);
    }
}

void selftest_report_forever(void)
{
    for (;;) {
        show_summary(6u);
        show_detail();
        led_all(0);
        board_delay_ms(1500u);
    }
}
