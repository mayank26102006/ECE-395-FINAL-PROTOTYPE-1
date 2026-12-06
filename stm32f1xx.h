#ifndef STM32F1XX_STUB_H
#define STM32F1XX_STUB_H
#include <stdint.h>

typedef struct { volatile uint32_t BRR; volatile uint32_t BSRR; volatile uint32_t CRH; volatile uint32_t CRL; volatile uint32_t IDR; volatile uint32_t ODR; } GPIO_TypeDef;
typedef struct { volatile uint32_t APB1ENR; volatile uint32_t APB2ENR; volatile uint32_t CFGR; volatile uint32_t CR; } RCC_TypeDef;
typedef struct { volatile uint32_t ACR; } FLASH_TypeDef;
typedef struct { volatile uint32_t CR1; volatile uint32_t CR2; volatile uint32_t DR; volatile uint32_t SR; } SPI_TypeDef;
typedef struct { volatile uint32_t EVCR; volatile uint32_t MAPR; volatile uint32_t EXTICR[4]; } AFIO_TypeDef;
typedef struct { volatile uint32_t CTRL; volatile uint32_t LOAD; volatile uint32_t VAL; } SysTick_Type;

extern GPIO_TypeDef *const GPIOA, *const GPIOB, *const GPIOC, *const GPIOD;
extern RCC_TypeDef  *const RCC;
extern FLASH_TypeDef *const FLASH;
extern SPI_TypeDef  *const SPI1, *const SPI2;
extern SysTick_Type *const SysTick;
extern AFIO_TypeDef *const AFIO;

#define FLASH_ACR_LATENCY 1u
#define FLASH_ACR_PRFTBE 1u
#define RCC_APB1ENR_SPI2EN 1u
#define RCC_APB2ENR_AFIOEN 1u
#define AFIO_MAPR_SWJ_CFG_Msk 0x07000000u
#define AFIO_MAPR_SWJ_CFG_JTAGDISABLE 0x02000000u
#define RCC_APB2ENR_IOPAEN 1u
#define RCC_APB2ENR_IOPBEN 1u
#define RCC_APB2ENR_SPI1EN 1u
#define RCC_CFGR_HPRE 1u
#define RCC_CFGR_HPRE_DIV1 1u
#define RCC_CFGR_PLLMULL 1u
#define RCC_CFGR_PLLMULL9 1u
#define RCC_CFGR_PLLSRC 1u
#define RCC_CFGR_PLLXTPRE 1u
#define RCC_CFGR_PPRE1 1u
#define RCC_CFGR_PPRE1_DIV2 1u
#define RCC_CFGR_PPRE2 1u
#define RCC_CFGR_PPRE2_DIV1 1u
#define RCC_CFGR_SW 1u
#define RCC_CFGR_SWS 1u
#define RCC_CFGR_SWS_PLL 1u
#define RCC_CFGR_SW_PLL 1u
#define RCC_CFGR_USBPRE 1u
#define RCC_CR_HSEON 1u
#define RCC_CR_HSERDY 1u
#define RCC_CR_PLLON 1u
#define RCC_CR_PLLRDY 1u
#define SPI_CR1_MSTR 1u
#define SPI_CR1_SPE 1u
#define SPI_CR1_SSI 1u
#define SPI_CR1_SSM 1u
#define SPI_SR_BSY 1u
#define SPI_SR_RXNE 1u
#define SPI_SR_TXE 1u
#define SysTick_CTRL_CLKSOURCE_Msk 1u
#define SysTick_CTRL_COUNTFLAG_Msk 1u
#define SysTick_CTRL_ENABLE_Msk 1u
#endif
