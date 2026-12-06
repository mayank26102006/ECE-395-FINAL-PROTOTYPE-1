module carrier_top (
    input  logic clk_25mhz,
    input  logic sck,
    input  logic cs_n,
    input  logic mosi,
    output logic miso
);

    logic rst;
    por #(.CYCLES(1024)) u_por (
        .clk     (clk_25mhz),
        .btn_rst (1'b0),
        .rst     (rst)
    );

    logic busy, ready;
    ising_top u_ising (
        .clk     (clk_25mhz),
        .rst     (rst),
        .sck     (sck),
        .mosi    (mosi),
        .miso    (miso),
        .cs_n    (cs_n),
        .busy_o  (busy),
        .ready_o (ready)
    );
endmodule
