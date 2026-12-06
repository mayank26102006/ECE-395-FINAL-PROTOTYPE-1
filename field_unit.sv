module field_unit #(
    parameter int NUM_TERMS = 16,
    parameter int CHUNK     = 4
) (
    input  logic signed [NUM_TERMS*8-1:0] jcol,
    input  logic        [NUM_TERMS-1:0]   w_nz,
    input  logic        [NUM_TERMS-1:0]   w_neg,
    input  logic                          shift,
    output logic signed [15:0]            delta
);

    localparam int NCH    = NUM_TERMS / CHUNK;
    localparam int PW     = 9 + $clog2(CHUNK);
    localparam int LEVELS = (NCH <= 1) ? 0 : $clog2(NCH);
    localparam int TW     = PW + LEVELS;

    logic signed [TW-1:0] lvl [0:LEVELS][0:NCH-1];

    genvar gc, gl, gi;
    generate
        for (gc = 0; gc < NCH; gc++) begin : g_chunk
            logic signed [PW-1:0] p;
            always_comb begin
                p = '0;
                for (int t = gc*CHUNK; t < (gc+1)*CHUNK; t++) begin
                    logic signed [7:0] jv;

                    jv = w_nz[t] ? $signed(jcol[t*8 +: 8]) : 8'sd0;
                    if (w_neg[t])
                        p = p - {{(PW-8){jv[7]}}, jv};
                    else
                        p = p + {{(PW-8){jv[7]}}, jv};
                end
            end
            assign lvl[0][gc] = {{(TW-PW){p[PW-1]}}, p};
        end
        for (gl = 0; gl < LEVELS; gl++) begin : g_level
            for (gi = 0; gi < NCH; gi++) begin : g_add
                if (gi < (NCH >> (gl + 1)))
                    assign lvl[gl+1][gi] = lvl[gl][2*gi] + lvl[gl][2*gi+1];
                else
                    assign lvl[gl+1][gi] = '0;
            end
        end
    endgenerate

    logic signed [TW:0] sum_ext;
    always_comb begin
        sum_ext = {lvl[LEVELS][0][TW-1], lvl[LEVELS][0]};
        if (shift)
            sum_ext = sum_ext <<< 1;
        delta = {{(16-TW-1){sum_ext[TW]}}, sum_ext};
    end
endmodule
