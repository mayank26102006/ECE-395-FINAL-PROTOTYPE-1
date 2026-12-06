#include "board.h"
#include "fpga_cfg.h"

#define DONE_TIMEOUT_MS   5000u
#define INITN_TIMEOUT_MS   100u
#define PG_TIMEOUT_MS      100u
#define PROGN_LOW_MS         1u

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

void fpga_cfg_init(void)
{
    RCC->APB2ENR |= RCC_APB2ENR_IOPBEN;

    FPGA_PROGN_PORT->BSRR = (1u << FPGA_PROGN_PIN);
    board_gpio_config(FPGA_PROGN_PORT, FPGA_PROGN_PIN, GPIO_OUT_OD_50MHZ);

    FPGA_CLKEN_PORT->BSRR = (1u << FPGA_CLKEN_PIN);
    board_gpio_config(FPGA_CLKEN_PORT, FPGA_CLKEN_PIN, GPIO_OUT_PP_50MHZ);

    board_gpio_config(FPGA_INITN_PORT, FPGA_INITN_PIN, GPIO_IN_FLOATING);
    board_gpio_config(FPGA_DONE_PORT,  FPGA_DONE_PIN,  GPIO_IN_FLOATING);
    board_gpio_config(PG_1V1_PORT,     PG_1V1_PIN,     GPIO_IN_FLOATING);
}

int fpga_cfg_done(void)
{
    return pin_high(FPGA_DONE_PORT, FPGA_DONE_PIN);
}

fpga_cfg_status_t fpga_cfg_bringup(void)
{
    if (wait_pin(PG_1V1_PORT, PG_1V1_PIN, 1, PG_TIMEOUT_MS) != 0) {
        return FPGA_CFG_NO_PG;
    }

    if (fpga_cfg_done()) {
        return FPGA_CFG_OK;
    }

    FPGA_PROGN_PORT->BRR  = (1u << FPGA_PROGN_PIN);
    board_delay_ms(PROGN_LOW_MS);
    FPGA_PROGN_PORT->BSRR = (1u << FPGA_PROGN_PIN);

    if (wait_pin(FPGA_INITN_PORT, FPGA_INITN_PIN, 1, INITN_TIMEOUT_MS) != 0) {
        return FPGA_CFG_NO_INITN;
    }

    if (wait_pin(FPGA_DONE_PORT, FPGA_DONE_PIN, 1, DONE_TIMEOUT_MS) != 0) {
        return FPGA_CFG_NO_DONE;
    }

    return FPGA_CFG_OK;
}
