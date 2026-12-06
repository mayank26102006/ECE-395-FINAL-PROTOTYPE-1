module energy #(
    parameter int NUM_SPINS = 64,
    localparam int H_BASE   = NUM_SPINS * NUM_SPINS,
    localparam int IDXW     = $clog2(NUM_SPINS + 1)
) (
input  logic                  clk,
    input  logic                  rst,

    input  logic                  start,
    input  logic                  clear,
    input  logic [NUM_SPINS-1:0]  spins,

    output logic        [12:0]    cm_raddr,
    input  logic signed [7:0]     cm_rdata,

    output logic                  busy,
    output logic                  energy_valid,
    output logic signed [31:0]    energy
);

    typedef enum logic [1:0] {E_IDLE, E_RUN, E_FLUSH, E_DONE} e_state_t;
    e_state_t state;

    logic [IDXW-1:0] row, col;
    logic [IDXW-1:0] row_d, col_d;
    logic            rd_valid_d;
    logic signed [31:0] acc;

    assign busy = (state != E_IDLE);

    always_comb begin
        cm_raddr = 13'd0;
        if (state == E_RUN) begin
            if (row < NUM_SPINS)
                cm_raddr = row * NUM_SPINS + col;
            else
                cm_raddr = H_BASE + col;
        end
    end

    logic signed [31:0] term;
    always_comb begin
        logic positive;
        if (row_d < NUM_SPINS) begin
            positive = ~(spins[row_d] ^ spins[col_d]);
            term     = {{24{cm_rdata[7]}}, cm_rdata};
        end else begin
            positive = spins[col_d];
            term     = {{23{cm_rdata[7]}}, cm_rdata, 1'b0};
        end
        if (!positive)
            term = -term;
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state        <= E_IDLE;
            row          <= '0;
            col          <= '0;
            row_d        <= '0;
            col_d        <= '0;
            rd_valid_d   <= 1'b0;
            acc          <= '0;
            energy       <= '0;
            energy_valid <= 1'b0;
        end else begin
            rd_valid_d <= 1'b0;

            case (state)
                E_IDLE: begin
                    if (start) begin
                        row          <= '0;
                        col          <= '0;
                        acc          <= '0;
                        energy_valid <= 1'b0;
                        state        <= E_RUN;
                    end
                end

                E_RUN: begin
                    row_d      <= row;
                    col_d      <= col;
                    rd_valid_d <= 1'b1;

                    if (col == NUM_SPINS - 1) begin
                        col <= '0;
                        if (row == NUM_SPINS)
                            state <= E_FLUSH;
                        else
                            row <= row + 1'b1;
                    end else begin
                        col <= col + 1'b1;
                    end
                end

                E_FLUSH: state <= E_DONE;

                E_DONE: begin
                    energy       <= -acc;
                    energy_valid <= 1'b1;
                    state        <= E_IDLE;
                end
            endcase

            if (rd_valid_d)
                acc <= acc + term;

            if (clear) begin
                energy_valid <= 1'b0;
                state        <= E_IDLE;
                rd_valid_d   <= 1'b0;
            end
        end
    end
endmodule
