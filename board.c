#include "board.h"

void board_gpio_config(GPIO_TypeDef *port, uint32_t pin, uint32_t mode_cnf)
{
    volatile uint32_t *reg = (pin < 8u) ? &port->CRL : &port->CRH;
    uint32_t shift = (pin & 7u) * 4u;
    *reg = (*reg & ~(0xFu << shift)) | ((mode_cnf & 0xFu) << shift);
}

void board_led_init(void)
{
    RCC->APB2ENR |= (LED_PORT == GPIOA) ? RCC_APB2ENR_IOPAEN
                                        : RCC_APB2ENR_IOPBEN;
    LED_PORT->BRR = (1u << LED_PIN);
    board_gpio_config(LED_PORT, LED_PIN, GPIO_OUT_PP_50MHZ);
}

void board_led(int on)
{
    if (on) {
        LED_PORT->BSRR = (1u << LED_PIN);
    } else {
        LED_PORT->BRR = (1u << LED_PIN);
    }
}

void board_delay_ms(uint32_t ms)
{
    SysTick->LOAD = (HCLK_HZ / 1000u) - 1u;
    SysTick->VAL  = 0u;
    SysTick->CTRL = SysTick_CTRL_CLKSOURCE_Msk | SysTick_CTRL_ENABLE_Msk;
    (void)SysTick->CTRL;
    while (ms--) {
        while (!(SysTick->CTRL & SysTick_CTRL_COUNTFLAG_Msk)) {
        }
    }
    SysTick->CTRL = 0u;
}

void board_blink_forever(uint32_t on_ms, uint32_t off_ms)
{
    for (;;) {
        board_led(1);
        board_delay_ms(on_ms);
        board_led(0);
        board_delay_ms(off_ms);
    }
}
