module coupling_mem (
    input  logic               clk,

    input  logic               we,
    input  logic [12:0]        waddr,
    input  logic signed [7:0]  wdata,

    input  logic [12:0]        raddr,
    output logic signed [7:0]  rdata
);

    logic signed [7:0] mem [0:4159];

    always_ff @(posedge clk) begin
        if (we)
            mem[waddr] <= wdata;
        rdata <= mem[raddr];
    end
endmodule
