module lfsr #(

    parameter logic [15:0] SEED = 16'hACE1
) (
    input logic clk,
    input logic rst,
    input logic en,
    output logic[15:0] rng
);

    logic[15:0] next_rng;

    localparam logic[15:0] reset_seed = SEED;

  always_comb begin
            next_rng[15] = rng[0];
            next_rng[14] = rng[15] ^ rng[0];
            next_rng[13] = rng[14];
            next_rng[12] = rng[13];
            next_rng[11] = rng[12] ^ rng[0];
            next_rng[10] = rng[11];
            next_rng[9]  = rng[10] ^ rng[0];
            next_rng[8]  = rng[9];
            next_rng[7]  = rng[8];
            next_rng[6]  = rng[7] ^ rng[0];
            next_rng[5]  = rng[6];
            next_rng[4]  = rng[5];
            next_rng[3]  = rng[4];
            next_rng[2]  = rng[3] ^ rng[0];
            next_rng[1]  = rng[2];
            next_rng[0]  = rng[1];
end

    always_ff @(posedge clk) begin
        rng <= (rst) ? reset_seed : next_rng;
    end
endmodule
