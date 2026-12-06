module ising_top #(
    parameter int NUM_SPINS = 64,

    parameter int FIELD_LANES = 4,
    parameter int NUM_PBITS = 16,

    localparam int NUM_BATCHES = NUM_SPINS / NUM_PBITS,
    localparam int BATCH_W     = (NUM_BATCHES <= 1) ? 1 : $clog2(NUM_BATCHES)
) (
    input  logic                          clk,
    input  logic                          rst,

    input  logic                          sck,
    input  logic                          mosi,
    output logic                          miso,
    input  logic                          cs_n,

    output logic                          busy_o,
    output logic                          ready_o
);

    logic               cm_we;
    logic [12:0]        cm_waddr;
    logic signed [7:0]  cm_wdata;

    logic [12:0]        cm_raddr;
    logic [12:0]        pa_raddr;
    logic [12:0]        e_raddr;
    logic               e_busy;
    logic signed [7:0]  cm_rdata;

    assign cm_raddr = e_busy ? e_raddr : pa_raddr;

    logic               start;
    logic               anneal_done;

    logic               energy_valid;
    logic signed [31:0] energy_val;

    logic                 hload_req, hload_done;
    logic                 load_req;
    logic [BATCH_W-1:0]   batch_sel;
    logic               load_done;
    logic                 prop_req, prop_init, prop_done;
    logic               sweep_en;
    logic               update_done;
    logic [7:0]         beta;

    logic [NUM_SPINS-1:0] spins_out;

    logic signed [NUM_PBITS*8-1:0] rand8_flat;

    lfsr_array #(
        .NUM_PBITS(NUM_PBITS)
    ) u_lfsr_array (
        .clk        (clk),
        .rst        (rst),
        .rand8_flat (rand8_flat)
    );

    coupling_mem u_coupling_mem (
        .clk   (clk),
        .we    (cm_we),
        .waddr (cm_waddr),
        .wdata (cm_wdata),
        .raddr (cm_raddr),
        .rdata (cm_rdata)
    );

    anneal_ctrl #(
        .NUM_BATCHES(NUM_BATCHES)
    ) u_anneal_ctrl (
        .clk         (clk),
        .rst         (rst),
        .start       (start),
        .hload_req   (hload_req),
        .hload_done  (hload_done),
        .load_req    (load_req),
        .batch_sel   (batch_sel),
        .load_done   (load_done),
        .prop_req    (prop_req),
        .prop_init   (prop_init),
        .prop_done   (prop_done),
        .sweep_en    (sweep_en),
        .update_done (update_done),
        .beta        (beta),
        .sweep_done  (),
        .anneal_done (anneal_done)
    );

    pbit_array #(
        .NUM_SPINS(NUM_SPINS),
        .NUM_PBITS(NUM_PBITS),
        .FIELD_LANES(FIELD_LANES)
    ) u_pbit_array (
        .clk         (clk),
        .rst         (rst),
        .hload_req   (hload_req),
        .hload_done  (hload_done),
        .load_req    (load_req),
        .batch_sel   (batch_sel),
        .load_done   (load_done),
        .prop_req    (prop_req),
        .prop_init   (prop_init),
        .prop_done   (prop_done),
        .sweep_en    (sweep_en),
        .update_done (update_done),
        .beta        (beta),
        .rand8_flat  (rand8_flat),
        .cm_raddr    (pa_raddr),
        .cm_rdata    (cm_rdata),
        .spins_out   (spins_out)
    );

    energy #(
        .NUM_SPINS(NUM_SPINS)
    ) u_energy (
        .clk          (clk),
        .rst          (rst),
        .start        (anneal_done),
        .clear        (start),
        .spins        (spins_out),
        .cm_raddr     (e_raddr),
        .cm_rdata     (cm_rdata),
        .busy         (e_busy),
        .energy_valid (energy_valid),
        .energy       (energy_val)
    );

    assign busy_o  = e_busy;
    assign ready_o = energy_valid;

    spi_slave u_spi_slave (
        .clk          (clk),
        .rst          (rst),
        .sck          (sck),
        .mosi         (mosi),
        .miso         (miso),
        .cs_n         (cs_n),
        .cm_we        (cm_we),
        .cm_waddr     (cm_waddr),
        .cm_wdata     (cm_wdata),
        .start        (start),
        .anneal_done  (anneal_done),
        .spins_out    (spins_out),
        .energy_valid (energy_valid),
        .energy_busy  (e_busy),
        .energy       (energy_val)
    );
endmodule
