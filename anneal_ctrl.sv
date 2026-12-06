module anneal_ctrl #(
    parameter int NUM_SWEEPS  = 200,
    parameter int NUM_BATCHES = 4,
    localparam int BATCH_W = (NUM_BATCHES <= 1) ? 1 : $clog2(NUM_BATCHES)
) (
    input  logic             clk,
    input  logic             rst,
    input  logic             start,

    output logic             hload_req,
    input  logic             hload_done,
    output logic             load_req,
    output logic [BATCH_W-1:0] batch_sel,
    input  logic             load_done,
    output logic             prop_req,
    output logic             prop_init,
    input  logic             prop_done,
    output logic             sweep_en,
    input  logic             update_done,

    output logic [7:0]       beta,
    output logic             sweep_done,
    output logic             anneal_done
);

    logic [7:0] beta_rom [0:NUM_SWEEPS-1];
    initial begin
        beta_rom[0] = 8'h01;
        beta_rom[1] = 8'h01;
        beta_rom[2] = 8'h01;
        beta_rom[3] = 8'h02;
        beta_rom[4] = 8'h02;
        beta_rom[5] = 8'h02;
        beta_rom[6] = 8'h02;
        beta_rom[7] = 8'h02;
        beta_rom[8] = 8'h03;
        beta_rom[9] = 8'h03;
        beta_rom[10] = 8'h03;
        beta_rom[11] = 8'h03;
        beta_rom[12] = 8'h04;
        beta_rom[13] = 8'h04;
        beta_rom[14] = 8'h04;
        beta_rom[15] = 8'h04;
        beta_rom[16] = 8'h05;
        beta_rom[17] = 8'h05;
        beta_rom[18] = 8'h05;
        beta_rom[19] = 8'h05;
        beta_rom[20] = 8'h06;
        beta_rom[21] = 8'h06;
        beta_rom[22] = 8'h06;
        beta_rom[23] = 8'h06;
        beta_rom[24] = 8'h06;
        beta_rom[25] = 8'h07;
        beta_rom[26] = 8'h07;
        beta_rom[27] = 8'h07;
        beta_rom[28] = 8'h07;
        beta_rom[29] = 8'h08;
        beta_rom[30] = 8'h08;
        beta_rom[31] = 8'h08;
        beta_rom[32] = 8'h08;
        beta_rom[33] = 8'h09;
        beta_rom[34] = 8'h09;
        beta_rom[35] = 8'h09;
        beta_rom[36] = 8'h09;
        beta_rom[37] = 8'h0a;
        beta_rom[38] = 8'h0a;
        beta_rom[39] = 8'h0a;
        beta_rom[40] = 8'h0a;
        beta_rom[41] = 8'h0b;
        beta_rom[42] = 8'h0b;
        beta_rom[43] = 8'h0b;
        beta_rom[44] = 8'h0b;
        beta_rom[45] = 8'h0b;
        beta_rom[46] = 8'h0c;
        beta_rom[47] = 8'h0c;
        beta_rom[48] = 8'h0c;
        beta_rom[49] = 8'h0c;
        beta_rom[50] = 8'h0d;
        beta_rom[51] = 8'h0d;
        beta_rom[52] = 8'h0d;
        beta_rom[53] = 8'h0d;
        beta_rom[54] = 8'h0e;
        beta_rom[55] = 8'h0e;
        beta_rom[56] = 8'h0e;
        beta_rom[57] = 8'h0e;
        beta_rom[58] = 8'h0f;
        beta_rom[59] = 8'h0f;
        beta_rom[60] = 8'h0f;
        beta_rom[61] = 8'h0f;
        beta_rom[62] = 8'h10;
        beta_rom[63] = 8'h10;
        beta_rom[64] = 8'h10;
        beta_rom[65] = 8'h10;
        beta_rom[66] = 8'h10;
        beta_rom[67] = 8'h11;
        beta_rom[68] = 8'h11;
        beta_rom[69] = 8'h11;
        beta_rom[70] = 8'h11;
        beta_rom[71] = 8'h12;
        beta_rom[72] = 8'h12;
        beta_rom[73] = 8'h12;
        beta_rom[74] = 8'h12;
        beta_rom[75] = 8'h13;
        beta_rom[76] = 8'h13;
        beta_rom[77] = 8'h13;
        beta_rom[78] = 8'h13;
        beta_rom[79] = 8'h14;
        beta_rom[80] = 8'h14;
        beta_rom[81] = 8'h14;
        beta_rom[82] = 8'h14;
        beta_rom[83] = 8'h14;
        beta_rom[84] = 8'h15;
        beta_rom[85] = 8'h15;
        beta_rom[86] = 8'h15;
        beta_rom[87] = 8'h15;
        beta_rom[88] = 8'h16;
        beta_rom[89] = 8'h16;
        beta_rom[90] = 8'h16;
        beta_rom[91] = 8'h16;
        beta_rom[92] = 8'h17;
        beta_rom[93] = 8'h17;
        beta_rom[94] = 8'h17;
        beta_rom[95] = 8'h17;
        beta_rom[96] = 8'h18;
        beta_rom[97] = 8'h18;
        beta_rom[98] = 8'h18;
        beta_rom[99] = 8'h18;
        beta_rom[100] = 8'h19;
        beta_rom[101] = 8'h19;
        beta_rom[102] = 8'h19;
        beta_rom[103] = 8'h19;
        beta_rom[104] = 8'h19;
        beta_rom[105] = 8'h1a;
        beta_rom[106] = 8'h1a;
        beta_rom[107] = 8'h1a;
        beta_rom[108] = 8'h1a;
        beta_rom[109] = 8'h1b;
        beta_rom[110] = 8'h1b;
        beta_rom[111] = 8'h1b;
        beta_rom[112] = 8'h1b;
        beta_rom[113] = 8'h1c;
        beta_rom[114] = 8'h1c;
        beta_rom[115] = 8'h1c;
        beta_rom[116] = 8'h1c;
        beta_rom[117] = 8'h1d;
        beta_rom[118] = 8'h1d;
        beta_rom[119] = 8'h1d;
        beta_rom[120] = 8'h1d;
        beta_rom[121] = 8'h1d;
        beta_rom[122] = 8'h1e;
        beta_rom[123] = 8'h1e;
        beta_rom[124] = 8'h1e;
        beta_rom[125] = 8'h1e;
        beta_rom[126] = 8'h1f;
        beta_rom[127] = 8'h1f;
        beta_rom[128] = 8'h1f;
        beta_rom[129] = 8'h1f;
        beta_rom[130] = 8'h20;
        beta_rom[131] = 8'h20;
        beta_rom[132] = 8'h20;
        beta_rom[133] = 8'h20;
        beta_rom[134] = 8'h21;
        beta_rom[135] = 8'h21;
        beta_rom[136] = 8'h21;
        beta_rom[137] = 8'h21;
        beta_rom[138] = 8'h22;
        beta_rom[139] = 8'h22;
        beta_rom[140] = 8'h22;
        beta_rom[141] = 8'h22;
        beta_rom[142] = 8'h22;
        beta_rom[143] = 8'h23;
        beta_rom[144] = 8'h23;
        beta_rom[145] = 8'h23;
        beta_rom[146] = 8'h23;
        beta_rom[147] = 8'h24;
        beta_rom[148] = 8'h24;
        beta_rom[149] = 8'h24;
        beta_rom[150] = 8'h24;
        beta_rom[151] = 8'h25;
        beta_rom[152] = 8'h25;
        beta_rom[153] = 8'h25;
        beta_rom[154] = 8'h25;
        beta_rom[155] = 8'h26;
        beta_rom[156] = 8'h26;
        beta_rom[157] = 8'h26;
        beta_rom[158] = 8'h26;
        beta_rom[159] = 8'h27;
        beta_rom[160] = 8'h27;
        beta_rom[161] = 8'h27;
        beta_rom[162] = 8'h27;
        beta_rom[163] = 8'h27;
        beta_rom[164] = 8'h28;
        beta_rom[165] = 8'h28;
        beta_rom[166] = 8'h28;
        beta_rom[167] = 8'h28;
        beta_rom[168] = 8'h29;
        beta_rom[169] = 8'h29;
        beta_rom[170] = 8'h29;
        beta_rom[171] = 8'h29;
        beta_rom[172] = 8'h2a;
        beta_rom[173] = 8'h2a;
        beta_rom[174] = 8'h2a;
        beta_rom[175] = 8'h2a;
        beta_rom[176] = 8'h2b;
        beta_rom[177] = 8'h2b;
        beta_rom[178] = 8'h2b;
        beta_rom[179] = 8'h2b;
        beta_rom[180] = 8'h2b;
        beta_rom[181] = 8'h2c;
        beta_rom[182] = 8'h2c;
        beta_rom[183] = 8'h2c;
        beta_rom[184] = 8'h2c;
        beta_rom[185] = 8'h2d;
        beta_rom[186] = 8'h2d;
        beta_rom[187] = 8'h2d;
        beta_rom[188] = 8'h2d;
        beta_rom[189] = 8'h2e;
        beta_rom[190] = 8'h2e;
        beta_rom[191] = 8'h2e;
        beta_rom[192] = 8'h2e;
        beta_rom[193] = 8'h2f;
        beta_rom[194] = 8'h2f;
        beta_rom[195] = 8'h2f;
        beta_rom[196] = 8'h2f;
        beta_rom[197] = 8'h30;
        beta_rom[198] = 8'h30;
        beta_rom[199] = 8'h30;
    end

    typedef enum logic [3:0] {
        S_IDLE,
        S_HLOAD, S_WAIT_HLOAD, S_ILOAD, S_WAIT_ILOAD, S_IPROP, S_WAIT_IPROP, S_INEXT,
        S_UPDATE, S_WAIT_UPDATE, S_LOAD, S_WAIT_LOAD, S_PROP, S_WAIT_PROP,
        S_NEXT, S_DONE
    } state_t;
    state_t state;

    logic [7:0]         sweep_cnt;
    logic [BATCH_W-1:0] batch_cnt;
    logic [BATCH_W-1:0] init_batch;

    assign batch_sel = (state == S_ILOAD || state == S_WAIT_ILOAD ||
                        state == S_IPROP || state == S_WAIT_IPROP) ? init_batch : batch_cnt;
    assign beta      = beta_rom[sweep_cnt];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state       <= S_IDLE;
            sweep_cnt   <= 8'd0;
            batch_cnt   <= '0;
            init_batch  <= '0;
            hload_req   <= 1'b0;
            load_req    <= 1'b0;
            prop_req    <= 1'b0;
            prop_init   <= 1'b0;
            sweep_en    <= 1'b0;
            sweep_done  <= 1'b0;
            anneal_done <= 1'b0;
        end else begin
            hload_req   <= 1'b0;
            load_req    <= 1'b0;
            prop_req    <= 1'b0;
            sweep_en    <= 1'b0;
            sweep_done  <= 1'b0;
            anneal_done <= 1'b0;

            case (state)
                S_IDLE: begin
                    if (start) begin
                        sweep_cnt  <= 8'd0;
                        batch_cnt  <= '0;
                        init_batch <= '0;
                        state      <= S_HLOAD;
                    end
                end

                S_HLOAD: begin
                    hload_req <= 1'b1;
                    state     <= S_WAIT_HLOAD;
                end
                S_WAIT_HLOAD: begin
                    if (hload_done) state <= S_ILOAD;
                end
                S_ILOAD: begin
                    load_req <= 1'b1;
                    state    <= S_WAIT_ILOAD;
                end
                S_WAIT_ILOAD: begin
                    if (load_done) state <= S_IPROP;
                end
                S_IPROP: begin
                    prop_req  <= 1'b1;
                    prop_init <= 1'b1;
                    state     <= S_WAIT_IPROP;
                end
                S_WAIT_IPROP: begin
                    if (prop_done) state <= S_INEXT;
                end
                S_INEXT: begin
                    prop_init <= 1'b0;
                    if (init_batch == NUM_BATCHES - 1) begin
                        init_batch <= '0;
                        state      <= S_UPDATE;
                    end else begin
                        init_batch <= init_batch + 1'b1;
                        state      <= S_ILOAD;
                    end
                end

                S_UPDATE: begin
                    sweep_en <= 1'b1;
                    state    <= S_WAIT_UPDATE;
                end
                S_WAIT_UPDATE: begin
                    if (update_done) state <= S_LOAD;
                end
                S_LOAD: begin
                    load_req <= 1'b1;
                    state    <= S_WAIT_LOAD;
                end
                S_WAIT_LOAD: begin
                    if (load_done) state <= S_PROP;
                end
                S_PROP: begin
                    prop_req  <= 1'b1;
                    prop_init <= 1'b0;
                    state     <= S_WAIT_PROP;
                end
                S_WAIT_PROP: begin
                    if (prop_done) state <= S_NEXT;
                end

                S_NEXT: begin
                    if (batch_cnt == NUM_BATCHES - 1) begin
                        batch_cnt  <= '0;
                        sweep_done <= 1'b1;
                        if (sweep_cnt == NUM_SWEEPS - 1) begin
                            state <= S_DONE;
                        end else begin
                            sweep_cnt <= sweep_cnt + 8'd1;
                            state     <= S_UPDATE;
                        end
                    end else begin
                        batch_cnt <= batch_cnt + 1'b1;
                        state     <= S_UPDATE;
                    end
                end

                S_DONE: begin
                    anneal_done <= 1'b1;
                    state       <= S_IDLE;
                end
            endcase
        end
    end
endmodule
