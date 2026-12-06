#ifndef BOARD_H
#define BOARD_H

#include <stdint.h>
#include "stm32f1xx.h"

#define SYSCLK_HZ 72000000u
#define HCLK_HZ   72000000u
#define APB1_HZ   36000000u
#define APB2_HZ   72000000u

#define FPGA_CS_PORT GPIOA
#define FPGA_CS_PIN  4u

#define MRAM_CS_PORT GPIOB
#define MRAM_CS_PIN  12u

#define FPGA_INITN_PORT   GPIOB
#define FPGA_INITN_PIN    0u
#define FPGA_DONE_PORT    GPIOB
#define FPGA_DONE_PIN     1u
#define FPGA_PROGN_PORT   GPIOB
#define FPGA_PROGN_PIN    6u
#define FPGA_CLKEN_PORT   GPIOB
#define FPGA_CLKEN_PIN    5u
#define PG_1V1_PORT       GPIOB
#define PG_1V1_PIN        7u

#define LED_PORT GPIOA
#define LED_PIN  0u

#define GPIO_IN_ANALOG      0x0u
#define GPIO_IN_FLOATING    0x4u
#define GPIO_IN_PULL        0x8u
#define GPIO_OUT_PP_50MHZ   0x3u
#define GPIO_OUT_OD_50MHZ   0x7u
#define GPIO_AF_PP_50MHZ    0xBu
#define GPIO_AF_OD_50MHZ    0xFu

void board_gpio_config(GPIO_TypeDef *port, uint32_t pin, uint32_t mode_cnf);

void board_led_init(void);
void board_led(int on);

void board_delay_ms(uint32_t ms);

void board_blink_forever(uint32_t on_ms, uint32_t off_ms);
#endif
