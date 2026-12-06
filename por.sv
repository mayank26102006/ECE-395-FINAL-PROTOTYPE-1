module por #(
    parameter int CYCLES = 1024
) (
    input  logic clk,
    input  logic btn_rst,
    output logic rst
);
    localparam int W = $clog2(CYCLES);

    logic [W-1:0] cnt   = '0;
    logic         ready = 1'b0;

    always_ff @(posedge clk) begin
        if (cnt != W'(CYCLES-1)) begin
            cnt   <= cnt + 1'b1;
            ready <= 1'b0;
        end else begin
            ready <= 1'b1;
        end
    end

    logic [1:0] btn_sync = 2'b00;
    always_ff @(posedge clk)
        btn_sync <= {btn_sync[0], btn_rst};

    assign rst = ~ready | btn_sync[1];
endmodule
