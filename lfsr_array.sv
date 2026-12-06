module lfsr_array #(
    parameter int NUM_PBITS = 16
) (
    input  logic                          clk,
    input  logic                          rst,
    output logic signed [NUM_PBITS*8-1:0] rand8_flat
);

    localparam int NUM_SEEDS = 16;

    function automatic logic [15:0] seed_lut(input int idx);
        case (idx)
            0:  seed_lut = 16'hACE1;
            1:  seed_lut = 16'h5016;
            2:  seed_lut = 16'hDAA0;
            3:  seed_lut = 16'h14DF;
            4:  seed_lut = 16'h5633;
            5:  seed_lut = 16'hC0AF;
            6:  seed_lut = 16'hBAAF;
            7:  seed_lut = 16'h84C3;
            8:  seed_lut = 16'hB176;
            9:  seed_lut = 16'h75D7;
            10: seed_lut = 16'h1734;
            11: seed_lut = 16'h3971;
            12: seed_lut = 16'hEFE7;
            13: seed_lut = 16'hF988;
            14: seed_lut = 16'hF1E5;
            15: seed_lut = 16'h9187;
            default: seed_lut = 16'hACE1;
        endcase
    endfunction

    logic [15:0] rng [0:NUM_PBITS-1];

    genvar gk;
    generate
        for (gk = 0; gk < NUM_PBITS; gk++) begin : g_lfsr
            lfsr #(
                .SEED (seed_lut(gk % NUM_SEEDS))
            ) u_lfsr (
                .clk (clk),
                .rst (rst),
                .en  (1'b1),
                .rng (rng[gk])
            );
            assign rand8_flat[gk*8 +: 8] = rng[gk][7:0];
        end
    endgenerate
endmodule
