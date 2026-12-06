#include "stm32f1xx.h"
#include "board.h"
#include "spi_master.h"

#define SPI1_BR (3u << 3)
#define SPI2_BR (1u << 3)

static SPI_TypeDef *regs_of(spi_bus_t bus)
{
    return (bus == SPI_BUS_FPGA) ? SPI1 : SPI2;
}

static void cs_pin(spi_bus_t bus, GPIO_TypeDef **port, uint32_t *pin)
{
    if (bus == SPI_BUS_FPGA) {
        *port = FPGA_CS_PORT;
        *pin  = FPGA_CS_PIN;
    } else {
        *port = MRAM_CS_PORT;
        *pin  = MRAM_CS_PIN;
    }
}

void spi_master_init(void)
{
    RCC->APB2ENR |= RCC_APB2ENR_IOPAEN | RCC_APB2ENR_IOPBEN
                  | RCC_APB2ENR_SPI1EN;
    RCC->APB1ENR |= RCC_APB1ENR_SPI2EN;

    FPGA_CS_PORT->BSRR = (1u << FPGA_CS_PIN);
    MRAM_CS_PORT->BSRR = (1u << MRAM_CS_PIN);
    board_gpio_config(FPGA_CS_PORT, FPGA_CS_PIN, GPIO_OUT_PP_50MHZ);
    board_gpio_config(MRAM_CS_PORT, MRAM_CS_PIN, GPIO_OUT_PP_50MHZ);

    board_gpio_config(GPIOA, 5u, GPIO_AF_PP_50MHZ);
    board_gpio_config(GPIOA, 6u, GPIO_IN_FLOATING);
    board_gpio_config(GPIOA, 7u, GPIO_AF_PP_50MHZ);

    board_gpio_config(GPIOB, 13u, GPIO_AF_PP_50MHZ);
    board_gpio_config(GPIOB, 14u, GPIO_IN_FLOATING);
    board_gpio_config(GPIOB, 15u, GPIO_AF_PP_50MHZ);

    SPI1->CR1 = 0u;
    SPI1->CR2 = 0u;
    SPI1->CR1 = SPI1_BR | SPI_CR1_MSTR | SPI_CR1_SSM | SPI_CR1_SSI;
    SPI1->CR1 |= SPI_CR1_SPE;

    SPI2->CR1 = 0u;
    SPI2->CR2 = 0u;
    SPI2->CR1 = SPI2_BR | SPI_CR1_MSTR | SPI_CR1_SSM | SPI_CR1_SSI;
    SPI2->CR1 |= SPI_CR1_SPE;
}

void spi_select(spi_bus_t bus)
{
    GPIO_TypeDef *port;
    uint32_t pin;
    cs_pin(bus, &port, &pin);
    port->BRR = (1u << pin);
}

void spi_deselect(spi_bus_t bus)
{
    GPIO_TypeDef *port;
    uint32_t pin;
    cs_pin(bus, &port, &pin);
    port->BSRR = (1u << pin);
}

uint8_t spi_transfer(spi_bus_t bus, uint8_t tx)
{
    SPI_TypeDef *spi = regs_of(bus);

    while (!(spi->SR & SPI_SR_TXE)) {
    }

    *(volatile uint8_t *)&spi->DR = tx;

    while (!(spi->SR & SPI_SR_RXNE)) {
    }
    uint8_t rx = *(volatile uint8_t *)&spi->DR;

    while (spi->SR & SPI_SR_BSY) {
    }
    return rx;
}
