#include "stm32f1xx.h"
#include "board.h"
#include "system_clock.h"
#include "spi_master.h"
#include "mram.h"
#include "fpga_link.h"
#include "fpga_cfg.h"
#include "coupling_image.h"

#define PROVISION_MRAM_ON_BOOT 1

#define MRAM_IMAGE_ADDR 0x00000u

#define SOLVE_ATTEMPTS 8

#define RUN_TIMEOUT_MS 500u

_Static_assert(COUPLING_IMAGE_LEN == FPGA_COUPLING_BYTES,
               "coupling_image.h and fpga_link.h disagree on the image size");

static uint8_t image[FPGA_COUPLING_BYTES];

static int solve_once(int32_t *energy, uint64_t *spins)
{
    fpga_start_anneal();

    for (uint32_t ms = 0u; ms < RUN_TIMEOUT_MS; ms++) {
        if (fpga_result_ready()) {
            *energy = fpga_read_energy();
            *spins  = fpga_read_result();
            return 0;
        }
        board_delay_ms(1u);
    }
    return 1;
}

static void fault(unsigned pulses)
{
    for (;;) {
        for (unsigned i = 0u; i < pulses; i++) {
            board_led(1); board_delay_ms(180u);
            board_led(0); board_delay_ms(180u);
        }
        board_delay_ms(1200u);
    }
}

int main(void)
{
    system_clock_init();
    board_led_init();

    fpga_cfg_init();

    spi_master_init();

    if (mram_selftest() != 0) {
        board_blink_forever(60u, 60u);
    }

#if PROVISION_MRAM_ON_BOOT
    mram_write_protected(MRAM_IMAGE_ADDR, coupling_image, COUPLING_IMAGE_LEN);
#endif

    mram_read(MRAM_IMAGE_ADDR, image, FPGA_COUPLING_BYTES);

#if PROVISION_MRAM_ON_BOOT
    for (uint16_t i = 0u; i < FPGA_COUPLING_BYTES; i++) {
        if (image[i] != coupling_image[i]) {
            board_blink_forever(60u, 60u);
        }
    }
#endif

    switch (fpga_cfg_bringup()) {
        case FPGA_CFG_OK:       break;
        case FPGA_CFG_NO_PG:    fault(2u); break;
        case FPGA_CFG_NO_INITN: fault(4u); break;
        case FPGA_CFG_NO_DONE:  fault(5u); break;
    }

    fpga_write_image(image, FPGA_COUPLING_BYTES);

    int32_t  best_energy = 0;
    uint64_t best_spins  = 0u;
    int      have_result = 0;

    for (unsigned attempt = 0u; attempt < SOLVE_ATTEMPTS; attempt++) {
        int32_t  energy;
        uint64_t spins;

        board_led(1);
        if (solve_once(&energy, &spins) != 0) {
            board_led(0);
            continue;
        }
        board_led(0);

        if (!have_result || energy < best_energy) {
            best_energy = energy;
            best_spins  = spins;
            have_result = 1;
        }
        board_delay_ms(120u);
    }

    if (!have_result) {
        for (;;) {
            for (unsigned i = 0u; i < 3u; i++) {
                board_led(1);
                board_delay_ms(150u);
                board_led(0);
                board_delay_ms(150u);
            }
            board_delay_ms(900u);
        }
    }

    (void)best_spins;
    (void)best_energy;

    board_led(1);
    for (;;) {
    }
}
