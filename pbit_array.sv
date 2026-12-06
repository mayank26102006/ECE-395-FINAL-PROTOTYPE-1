module pbit_array #(
    parameter int NUM_SPINS = 64,
    parameter int NUM_PBITS = 16,

    parameter int FIELD_LANES = NUM_PBITS,
    localparam int NUM_BATCHES = NUM_SPINS / NUM_PBITS,
    localparam int BATCH_W     = (NUM_BATCHES <= 1) ? 1 : $clog2(NUM_BATCHES),
    localparam int KW          = (NUM_PBITS  <= 1) ? 1 : $clog2(NUM_PBITS),
    localparam int IW          = $clog2(NUM_SPINS),
    localparam int NUM_PASSES  = NUM_SPINS / FIELD_LANES,
    localparam int PASS_W      = (NUM_PASSES <= 1) ? 1 : $clog2(NUM_PASSES)
) (
    input  logic                             clk,
    input  logic                             rst,

    input  logic                             hload_req,
    output logic                             hload_done,

    input  logic                             load_req,
    input  logic        [BATCH_W-1:0]        batch_sel,
    output logic                             load_done,

    input  logic                             prop_req,
    input  logic                             prop_init,
    output logic                             prop_done,

    input  logic                             sweep_en,
    output logic                             update_done,

    input  logic        [7:0]                beta,
    input  logic signed [NUM_PBITS*8-1:0]    rand8_flat,

    output logic        [12:0]               cm_raddr,
    input  logic signed [7:0]                cm_rdata,

    output logic [NUM_SPINS-1:0]             spins_out
);

    logic [NUM_SPINS-1:0] spins_reg;
    logic signed [15:0]   field [0:NUM_SPINS-1];
    assign spins_out = spins_reg;

    logic signed [7:0] col_buf [0:NUM_PBITS-1][0:NUM_SPINS-1];

    logic [BATCH_W-1:0] batch_latched;

    typedef enum logic [2:0] {LD_IDLE, LD_H, LD_H_FLUSH, LD_COL, LD_COL_FLUSH, LD_DONE} ld_state_t;
    ld_state_t ld_state;

    logic [KW-1:0] c_cnt,  c_cnt_d;
    logic [IW-1:0] i_cnt,  i_cnt_d;
    logic          rd_valid_d;
    logic          ld_is_h, ld_is_h_d;

    always_comb begin
        cm_raddr = 13'd0;
        if (ld_state == LD_H)
            cm_raddr = 13'd4096 + i_cnt;
        else if (ld_state == LD_COL)
            cm_raddr = i_cnt * NUM_SPINS + (batch_latched * NUM_PBITS + c_cnt);
    end

    logic [PASS_W-1:0]  pass_cnt;
    logic               prop_run, prop_init_l;
    logic [NUM_PBITS-1:0] flip_nz, flip_neg;

    logic [NUM_PBITS-1:0] w_nz, w_neg;
    logic                 w_shift;
    always_comb begin
        if (prop_init_l) begin
            w_nz    = {NUM_PBITS{1'b1}};
            w_neg   = ~spins_reg[IW'(batch_latched)*NUM_PBITS +: NUM_PBITS];
            w_shift = 1'b0;
        end else begin
            w_nz    = flip_nz;
            w_neg   = flip_neg;
            w_shift = 1'b1;
        end
    end

    logic signed [15:0] delta [0:FIELD_LANES-1];
    genvar gk, gc;
    generate
        for (gk = 0; gk < FIELD_LANES; gk++) begin : g_lane
            logic signed [NUM_PBITS*8-1:0] jcol;
            logic [IW-1:0] lane_idx;
            assign lane_idx = IW'(pass_cnt) * FIELD_LANES + gk;
            for (gc = 0; gc < NUM_PBITS; gc++) begin : g_col
                assign jcol[gc*8 +: 8] = col_buf[gc][lane_idx];
            end
            field_unit #(
                .NUM_TERMS(NUM_PBITS)
            ) u_field (
                .jcol  (jcol),
                .w_nz  (w_nz),
                .w_neg (w_neg),
                .shift (w_shift),
                .delta (delta[gk])
            );
        end
    endgenerate

    logic [BATCH_W-1:0] eng_batch;
    assign eng_batch = sweep_en ? batch_sel : batch_latched;

    logic [NUM_PBITS-1:0] spin_next_arr, spin_valid_arr;
    generate
        for (gk = 0; gk < NUM_PBITS; gk++) begin : g_pbits
            logic [IW-1:0] eng_idx;
            assign eng_idx = IW'(eng_batch) * NUM_PBITS + gk;
            pbit_unit u_pbit (
                .clk        (clk),
                .rst        (rst),
                .en         (sweep_en),
                .field      (field[eng_idx]),
                .beta       (beta),
                .rand8      (rand8_flat[gk*8 +: 8]),
                .spin_next  (spin_next_arr[gk]),
                .spin_valid (spin_valid_arr[gk])
            );
        end
    endgenerate

    assign update_done = &spin_valid_arr;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            ld_state    <= LD_IDLE;
            c_cnt       <= '0;
            i_cnt       <= '0;
            c_cnt_d     <= '0;
            i_cnt_d     <= '0;
            rd_valid_d  <= 1'b0;
            ld_is_h     <= 1'b0;
            ld_is_h_d   <= 1'b0;
            load_done   <= 1'b0;
            hload_done  <= 1'b0;
            prop_done   <= 1'b0;
            prop_run    <= 1'b0;
            prop_init_l <= 1'b0;
            pass_cnt    <= '0;
            flip_nz     <= '0;
            flip_neg    <= '0;
            spins_reg   <= '0;
            batch_latched <= '0;
            for (int i = 0; i < NUM_SPINS; i++) field[i] <= 16'sd0;
        end else begin
            load_done  <= 1'b0;
            hload_done <= 1'b0;
            prop_done  <= 1'b0;
            rd_valid_d <= 1'b0;

            if (load_req || sweep_en || prop_req)
                batch_latched <= batch_sel;

            case (ld_state)
                LD_IDLE: begin
                    if (hload_req) begin
                        i_cnt    <= '0;
                        ld_is_h  <= 1'b1;
                        ld_state <= LD_H;
                    end else if (load_req) begin
                        c_cnt    <= '0;
                        i_cnt    <= '0;
                        ld_is_h  <= 1'b0;
                        ld_state <= LD_COL;
                    end
                end

                LD_H: begin
                    i_cnt_d    <= i_cnt;
                    ld_is_h_d  <= 1'b1;
                    rd_valid_d <= 1'b1;
                    if (i_cnt == NUM_SPINS-1) ld_state <= LD_H_FLUSH;
                    else                      i_cnt    <= i_cnt + 1'b1;
                end

                LD_H_FLUSH: begin
                    hload_done <= 1'b1;
                    ld_state   <= LD_IDLE;
                end

                LD_COL: begin
                    c_cnt_d    <= c_cnt;
                    i_cnt_d    <= i_cnt;
                    ld_is_h_d  <= 1'b0;
                    rd_valid_d <= 1'b1;
                    if (i_cnt == NUM_SPINS-1) begin
                        i_cnt <= '0;
                        if (c_cnt == NUM_PBITS-1) ld_state <= LD_COL_FLUSH;
                        else                      c_cnt    <= c_cnt + 1'b1;
                    end else begin
                        i_cnt <= i_cnt + 1'b1;
                    end
                end

                LD_COL_FLUSH: begin
                    load_done <= 1'b1;
                    ld_state  <= LD_IDLE;
                end

                default: ld_state <= LD_IDLE;
            endcase

            if (rd_valid_d) begin
                if (ld_is_h_d) field[i_cnt_d]          <= {{8{cm_rdata[7]}}, cm_rdata};
                else           col_buf[c_cnt_d][i_cnt_d] <= cm_rdata;
            end

            if (update_done) begin
                logic [NUM_PBITS-1:0] cur;
                cur      = spins_reg[IW'(batch_latched)*NUM_PBITS +: NUM_PBITS];
                flip_nz  <= cur ^ spin_next_arr;
                flip_neg <= cur & ~spin_next_arr;
                spins_reg[IW'(batch_latched)*NUM_PBITS +: NUM_PBITS] <= spin_next_arr;
            end

            if (prop_req && !prop_run) begin
                prop_run    <= 1'b1;
                prop_init_l <= prop_init;
                pass_cnt    <= '0;
            end else if (prop_run) begin
                for (int k = 0; k < FIELD_LANES; k++) begin
                    logic [IW-1:0] fi;
                    fi = IW'(pass_cnt) * FIELD_LANES + IW'(k);
                    field[fi] <= field[fi] + delta[k];
                end
                if (pass_cnt == NUM_PASSES-1) begin
                    prop_run  <= 1'b0;
                    prop_done <= 1'b1;
                end else begin
                    pass_cnt <= pass_cnt + 1'b1;
                end
            end
        end
    end
endmodule
