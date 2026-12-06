# ECE395 — p-bit Ising Machine

16 p-bits on a Lattice ECP5, 64 Ising spins, an MR25H40 SPI MRAM holding the
coupling matrix J and the bias vector h, and an STM32F103C8T6 that is the sole
SPI master of the system. Demo target: a 4x4 Latin-square / Sudoku puzzle.

The source files carry no comments by project policy. This file is where the
build, the targets and the device numbers are recorded.

## Hardware this targets

| part | device |
|---|---|
| FPGA (carrier board) | **LFE5U-25F-8TG144** |
| MCU | STM32F103C8T6, LQFP48 |
| MRAM | Everspin MR25H40, 4 Mb SPI |
| config flash | Winbond W25Q32 — the ECP5 self-boots from it, CFG[2:0]=010 |
| FPGA clock | 25 MHz oscillator, pin 126 |

The carrier board is fabricated and is not changeable. Everything here is
written to fit it as built.

## FPGA build

```
./build.sh carrier25        # the carrier board, LFE5U-25F-8TG144   <- the real target
./build.sh carrier45        # same board populated with a 45F
./build.sh ulx3s45          # the ULX3S dev board, LFE5U-45F-6BG381
```

Overrides: `NUM_PBITS=`, `FIELD_LANES=`, `SPEED=`, `RTLDIR=`.
Output lands in `build/<target>_p<NUM_PBITS>_L<FIELD_LANES>/`.

Toolchain: OSS CAD Suite (yosys, nextpnr-ecp5, ecppack) installed at
`~/tools/oss-cad-suite`. Homebrew ships only the iCE40 half, which is why
`build.sh` pins `PATH`.

### carrier25 result

```
TRELLIS_COMB  17103 / 24288   70%
TRELLIS_FF    10268 / 24288   42%
MULT18X18D       16 /    28   57%
DP16KD            3 /    56    5%
TRELLIS_IO        5 /   197    2%
Fmax 34.23 MHz against a 25 MHz requirement — PASS
```

`FIELD_LANES` is the number of the 64 local fields corrected per cycle after a
batch of p-bits flips. It is **not** the p-bit count: all 16 p-bits still
decide simultaneously. At the old value of 16 the design was 106% of a 25F and
placement failed; at 4 it is 70% and routes. The cost is 64 extra propagate
cycles against a 4096-cycle column load per sweep, about +1.2% of run time.

## Simulation

```
./sim.sh                 # all five testbenches
./sim.sh sudoku_tb       # one of them
```

| testbench | covers |
|---|---|
| `lfsr_tb` | the 16 phase-offset LFSRs |
| `spi_slave_tb` | the SPI slave byte FSM and all five commands |
| `field_tb` | `field_unit`, the incremental local-field update |
| `energy_tb` | the streaming energy evaluator, including abort-on-clear |
| `sudoku_tb` | the whole chain, SPI in to SPI out, solving the real puzzle |

`sudoku_tb` loads `mem.txt` (4160 bytes: 4096 of J then 64 of h, Q4.4) and
passes when the machine reaches 32*E = -3328, the brute-force ground state.
Requires iverilog with `-g2012`.

## Firmware

`firmware/Core/` — register-level, no HAL. Build in STM32CubeIDE with MCU
`STM32F103C8Tx`; add `Core/Inc` to the include path and `Core/Src` to the
sources.

```
system_clock.c   HSE 8 MHz -> PLL x9 -> 72 MHz, APB1 36, APB2 72
board.c          pin map, LED on PA0, SysTick-flag delay
spi_master.c     SPI1 (PA4-7) -> FPGA at 4.5 MHz; SPI2 (PB12-15) -> MRAM at 9 MHz
mram.c           MR25H40 driver
fpga_cfg.c       clock enable, +1V1 power-good, PROGRAMN, INITN, DONE
fpga_link.c      the FPGA command protocol
coupling_image.h generated from mem.txt, 4160 bytes in flash
main.c           flash -> MRAM -> RAM -> FPGA, 8 attempts, keeps the lowest energy
```

Data path on every boot is deliberately `flash -> MRAM -> RAM -> FPGA`, so the
MRAM is genuinely in the loop rather than bypassed.

`firmware/hostcheck/check.sh` runs a host syntax check with clang against a
minimal CMSIS stand-in. It checks syntax, types and conversions only; it does
not validate register names against the real `stm32f1xx.h`.

### LED codes (D1 on PA0, the entire user interface)

| pattern | meaning |
|---|---|
| fast flutter, forever | MRAM did not respond, or read-back mismatched |
| two blinks, forever | +1V1 never reached regulation |
| four blinks, forever | FPGA never released INITN after PROGRAMN |
| five blinks, forever | FPGA never configured; the config flash is likely blank |
| three blinks, forever | FPGA configured but never finished a run |
| lit during a run | annealing |
| steady on | finished, best energy found |

## FPGA command protocol (`spi_slave.sv`, mode 0, 8-bit, MSB first)

| cmd | bytes | meaning |
|---|---|---|
| `0x01` | `addr_hi[4:0] addr_lo[7:0] data[7:0]` | one coupling_mem write |
| `0x02` | — | pulse start |
| `0x03` | + 1 dummy | `{5'b0, energy_busy, energy_valid, anneal_done}` |
| `0x04` | + 8 dummy | 64 spins, LSB-first |
| `0x05` | + 4 dummy | 32*E, signed, LSB-first |

A reply is clocked out on the byte sent immediately *after* its command. Poll
bit 1 (`energy_valid`), not bit 0 — bit 0 is a sticky flag that rises
thousands of cycles earlier.

## Pin mapping

`carrier_25f.lpf` and `carrier_45f.lpf` hold identical SITE numbers, because
TQFP144 exposes the same 98 I/O pin numbers on both dies. The board does not
change between them. What does change is that on the 25F, pins 126 (the 25 MHz
clock) and 127 (SCK) are plain I/O rather than PCLK pins — both still reach a
global network through general routing, which is why Fmax is 34 MHz rather
than the 41 MHz the 45F reaches.

## Layout

```
*.sv            RTL core, board wrappers and testbenches
*.lpf           pin constraints, one per board/device
build.sh        synthesis + place and route
sim.sh          testbench runner
mem.txt         the 4x4 puzzle as a coupling_mem image
*.py            problem generation and the reference model (host side, not shipped)
firmware/       STM32F103 application, host syntax check and the
                board bring-up self-test
```

## Board bring-up self-test

`firmware/Core/Src/selftest.c` is a standalone connectivity test for a freshly
assembled carrier board. It verifies the links the MCU can reach on its own and
reports the result on the five board LEDs, so a bad joint can be found without a
scope. The full LED decode table is in `firmware/LED_CODES.md`.

What it covers: the 1.1 V power-good line from U5, all four SPI2 wires to the
MR25H40 MRAM, the PROGRAMN / INITN / DONE control lines to the ECP5, and —
indirectly, by watching DONE rise — the four SPI wires between the ECP5 and the
W25Q32 configuration flash. It does not touch the STM32-to-FPGA SPI data link.

To run it, replace the body of `main()` with:

```c
system_clock_init();
selftest_init();
selftest_lamp_test();
spi_master_init();
selftest_run();
selftest_report_forever();
```

`spi_master_init()` must precede `selftest_run()` or the MRAM checks fail for
the wrong reason.

One hardware note that the code depends on: D3 is driven by PB4, which is
`NJTRST` at reset. The STM32F103 allocates PA13, PA14, PA15, PB3 and PB4 to the
debug port under the default `SWJ_CFG = 000`, so PB4 does not respond to GPIO
writes until JTAG is disabled. `selftest_init()` sets `SWJ_CFG = 010`, which
frees PB4 while leaving SWD on J2 working. Removing that write makes D3 appear
permanently dead and looks exactly like a bad solder joint.
