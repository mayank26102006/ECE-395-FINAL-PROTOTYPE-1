module pbit_unit (
    input  logic                clk,
    input  logic                rst,
    input  logic                en,
    input  logic signed [15:0]  field,
    input  logic        [7:0]   beta,
    input  logic signed [7:0]   rand8,
    output logic                spin_next,
    output logic                spin_valid
);

    logic signed [24:0] product;
    logic signed [20:0] scaled;
    logic signed [7:0]  addr_comb;
    always_comb begin
        product = field * $signed({1'b0, beta});
        scaled  = product >>> 4;
        if (scaled > 21'sd127)
            addr_comb = 8'sd127;
        else if (scaled < -21'sd128)
            addr_comb = -8'sd128;
        else
            addr_comb = scaled[7:0];
    end

    logic signed [7:0] addr_r, rand8_r;
    logic              valid_r1, valid_r2;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            addr_r   <= 8'sd0;
            rand8_r  <= 8'sd0;
            valid_r1 <= 1'b0;
            valid_r2 <= 1'b0;
        end else begin
            addr_r   <= addr_comb;
            rand8_r  <= rand8;
            valid_r1 <= en;
            valid_r2 <= valid_r1;
        end
    end

    logic signed [7:0] tanh_out;
    tanh_lut u_tanh_lut (
        .clk      (clk),
        .addr     (addr_r),
        .tanh_out (tanh_out)
    );

    logic signed [8:0] sum9;
    always_comb begin
        sum9 = {tanh_out[7], tanh_out} + {rand8_r[7], rand8_r};
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            spin_next  <= 1'b0;
            spin_valid <= 1'b0;
        end else begin
            spin_next  <= (sum9 > 9'sd0);
            spin_valid <= valid_r2;
        end
    end
endmodule
