module pulse_sync #(
    parameter bit SRC_IS_TOGGLE = 1'b0
) (
    input  logic src_clk,
    input  logic src_rst,
    input  logic src_pulse,

    input  logic dst_clk,
    input  logic dst_rst,
    output logic dst_pulse
);

    logic src_tog;

    generate
        if (SRC_IS_TOGGLE) begin : g_ext_toggle
            assign src_tog = src_pulse;
        end else begin : g_int_toggle
            logic src_tog_r;
            always_ff @(posedge src_clk or posedge src_rst) begin
                if (src_rst)
                    src_tog_r <= 1'b0;
                else if (src_pulse)
                    src_tog_r <= ~src_tog_r;
            end
            assign src_tog = src_tog_r;
        end
    endgenerate

    logic dst_tog_r1, dst_tog_r2, dst_tog_r3;
    always_ff @(posedge dst_clk or posedge dst_rst) begin
        if (dst_rst) begin
            dst_tog_r1 <= 1'b0;
            dst_tog_r2 <= 1'b0;
            dst_tog_r3 <= 1'b0;
        end else begin
            dst_tog_r1 <= src_tog;
            dst_tog_r2 <= dst_tog_r1;
            dst_tog_r3 <= dst_tog_r2;
        end
    end

    assign dst_pulse = dst_tog_r2 ^ dst_tog_r3;
endmodule
