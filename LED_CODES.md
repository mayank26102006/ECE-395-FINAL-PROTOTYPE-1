# Carrier board self-test — LED reference card

Target: STM32F103C8T6 on the Ising carrier board.
MCU-side connectivity test. Lit LED = that part WORKS.

## LED map

| LED | MCU pin |
|-----|---------|
| D1  | PA0  (through R18) |
| D6  | PB8  |
| D3  | PB4  |
| D4  | PB10 |
| D5  | PA3  |

## Phase 1 — lamp test (~4 s)

D1 -> D6 -> D3 -> D4 -> D5, one at a time, twice, then all five together.
Any LED dark here is a bad LED or joint. Do not trust the rest of the run
until all five light.

## Phase 2 — tests run silently (1-6 s)

## Phase 3 — summary (~3 s), lit = WORKING

| LED | Group | Lit means |
|-----|-------|-----------|
| D6 | POWER      | 1.1 V rail good, PG_1V1 wire good |
| D3 | MRAM       | all 4 SPI2 wires to U2 good |
| D4 | FPGA CTRL  | PROGRAMN / INITN / DONE all good |
| D5 | FLASH CFG  | FPGA read its bitstream out of U8 |
| D1 | solid = everything passed, blinking = something failed |

## Phase 4 — detail scan, 12 steps, 1.4 s each

Code is binary on the debug LEDs: D6=1, D3=2, D4=4, D5=8. Add them up.
D1 lit = that step PASSED. D1 dark = FAILED.

| Code | LEDs lit | Step | If D1 dark, suspect |
|------|----------|------|---------------------|
| 1  | D6          | PG_1V1            | U5.3 -> R23 -> U1.43 (PB7), or U5 not regulating |
| 2  | D3          | MRAM status read  | U1.25/PB12->U2.1 CS, U1.26/PB13->U2.6 SCK, U1.27/PB14<-U2.2 MISO |
| 3  | D6+D3       | WREN sets WEL     | U1.28/PB15->U2.5 MOSI, opcode not arriving |
| 4  | D4          | WRDI clears WEL   | MOSI/MISO round trip marginal |
| 5  | D6+D4       | data pattern      | SPI2 data path; read g_selftest.mram_first_bad_* over SWD |
| 6  | D3+D4       | address select    | address bytes on MOSI, or CS timing |
| 7  | D6+D3+D4    | DONE clears       | U4.56 -> R12 -> U1.19 (PB1) stuck high |
| 8  | D5          | INITN asserts     | U1.42/PB6 -> U4.57 PROGRAMN, or U4.55 -> R11 -> U1.18/PB0 INITN |
| 9  | D6+D5       | INITN releases    | INITN stuck low, FPGA not ready or R11 pull-up open |
| 10 | D3+D5       | DONE sets         | U8 path: CS U4.49/U8.1, CLK U4.54/U8.6, DI U4.47/U8.5, DO U4.46/U8.2 |
| 11 | D6+D3+D5    | config clean      | FLASH_DO (U4.46 <- U8.2) marginal, CRC error |
| 12 | D4+D5       | config time sane  | flash reads but far too slowly |

Codes 10 and 11 split the two flash failure modes:
10 alone = no data at all (open circuit).
11 = data arriving but corrupted (cold joint). The ECP5 pulls INITN low on
a CRC error, which is what the test watches for.

## Expected failures that are NOT hardware faults

If U8 has not been programmed yet, codes 10, 11 and 12 fail legitimately —
the FPGA has nothing to read. Program it first with
`openFPGALoader -c <cable> -f <bitstream>` or treat those three as expected.

## Not covered

FPGA_CLK_EN (PB5 -> Y1 pin 1 /OE) has no readback path. The MCU drives it
high so Y1 runs, but verifying it needs an FPGA-side bitstream test.

## PB4 / NJTRST

PB4 (D3) is NJTRST at reset and will NOT work as GPIO until JTAG is
disabled. selftest_init() does this:

    RCC->APB2ENR |= RCC_APB2ENR_AFIOEN;
    AFIO->MAPR = (AFIO->MAPR & ~AFIO_MAPR_SWJ_CFG_Msk)
               | AFIO_MAPR_SWJ_CFG_JTAGDISABLE;

SWD keeps working. Never use SWJ_CFG = 100, that kills SWD too.

## Repo rule

No comments in any source file. Rationale goes in README / this file.
