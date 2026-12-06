module ulx3s_top (
    input  logic       clk_25mhz,
    input  logic [6:0] btn,
    output logic [7:0] led,
    output logic       wifi_gpio0,

    input  logic       gp0,
    input  logic       gp1,
    input  logic       gp2,
    output logic       gp3
);

    assign wifi_gpio0 = 1'b1;

    logic rst;
    por #(.CYCLES(1024)) u_por (
        .clk     (clk_25mhz),
        .btn_rst (btn[1]),
        .rst     (rst)
    );

    logic busy, ready;
    ising_top u_ising (
        .clk     (clk_25mhz),
        .rst     (rst),
        .sck     (gp0),
        .mosi    (gp2),
        .miso    (gp3),
        .cs_n    (gp1),
        .busy_o  (busy),
        .ready_o (ready)
    );

    logic [23:0] hb;
    always_ff @(posedge clk_25mhz or posedge rst) begin
        if (rst) hb <= '0;
        else     hb <= hb + 1'b1;
    end

    assign led[0] = hb[23];
    assign led[1] = ~rst;
    assign led[2] = busy;
    assign led[3] = ready;
    assign led[4] = ~gp1;
    assign led[7:5] = 3'b000;
endmodule
