module spi_slave (
    input  logic               clk,
    input  logic               rst,

    input  logic               sck,
    input  logic               mosi,
    output logic               miso,
    input  logic               cs_n,

    output logic               cm_we,
    output logic [12:0]        cm_waddr,
    output logic signed [7:0]  cm_wdata,

    output logic               start,
    input  logic               anneal_done,

    input  logic [63:0]        spins_out,

    input  logic               energy_valid,
    input  logic               energy_busy,
    input  logic signed [31:0] energy
);

    localparam logic [7:0] CMD_WRITE    = 8'h01;
    localparam logic [7:0] CMD_START    = 8'h02;
    localparam logic [7:0] CMD_STATUS   = 8'h03;
    localparam logic [7:0] CMD_READ_RES = 8'h04;
    localparam logic [7:0] CMD_READ_EN  = 8'h05;

    logic [6:0] shift_in;
    logic [2:0] bit_cnt;
    logic [7:0] shift_out;
    logic [7:0] tx_byte;

    logic       byte_now;
    logic [7:0] rx_now;
    assign byte_now = (bit_cnt == 3'd7);
    assign rx_now   = {shift_in, mosi};

    always_ff @(posedge sck or posedge cs_n) begin
        if (cs_n) begin
            bit_cnt <= 3'd0;
        end else begin
            if (byte_now) begin
                bit_cnt  <= 3'd0;
            end else begin
                shift_in <= {shift_in[5:0], mosi};
                bit_cnt  <= bit_cnt + 3'd1;
            end
        end
    end

    always_ff @(negedge sck or posedge cs_n) begin
        if (cs_n)
            shift_out <= 8'h00;
        else if (bit_cnt == 3'd0)
            shift_out <= tx_byte;
        else
            shift_out <= {shift_out[6:0], 1'b0};
    end
    assign miso = shift_out[7];

    logic anneal_done_lat;
    always_ff @(posedge clk or posedge rst) begin
        if (rst)
            anneal_done_lat <= 1'b0;
        else if (start)
            anneal_done_lat <= 1'b0;
        else if (anneal_done)
            anneal_done_lat <= 1'b1;
    end

    logic done_s1,  done_s2;
    logic eval_s1,  eval_s2;
    logic ebusy_s1, ebusy_s2;
    always_ff @(posedge sck or posedge rst) begin
        if (rst) begin
            done_s1  <= 1'b0; done_s2  <= 1'b0;
            eval_s1  <= 1'b0; eval_s2  <= 1'b0;
            ebusy_s1 <= 1'b0; ebusy_s2 <= 1'b0;
        end else begin
            done_s1  <= anneal_done_lat; done_s2  <= done_s1;
            eval_s1  <= energy_valid;    eval_s2  <= eval_s1;
            ebusy_s1 <= energy_busy;     ebusy_s2 <= ebusy_s1;
        end
    end

    typedef enum logic [2:0] {
        CMD_IDLE, CMD_WR_A0, CMD_WR_A1, CMD_WR_D, CMD_RD_RESULT, CMD_RD_ENERGY
    } cmd_state_t;
    cmd_state_t cstate;

    logic [12:0] waddr_r;
    logic [2:0]  result_idx;
    logic [1:0]  energy_idx;

    logic cm_we_tog;
    logic start_tog;

    always_ff @(posedge sck or posedge cs_n) begin
        if (cs_n) begin
            cstate    <= CMD_IDLE;
            tx_byte   <= 8'h00;
        end else begin
            if (byte_now) begin
                case (cstate)
                    CMD_IDLE: begin
                        case (rx_now)
                            CMD_WRITE:  cstate <= CMD_WR_A0;
                            CMD_START:  ;
                            CMD_STATUS: tx_byte <= {5'b0, ebusy_s2, eval_s2, done_s2};
                            CMD_READ_RES: begin
                                cstate     <= CMD_RD_RESULT;
                                result_idx <= 3'd0;
                                tx_byte    <= spins_out[7:0];
                            end
                            CMD_READ_EN: begin
                                cstate     <= CMD_RD_ENERGY;
                                energy_idx <= 2'd0;
                                tx_byte    <= energy[7:0];
                            end
                            default: ;
                        endcase
                    end

                    CMD_WR_A0: begin
                        waddr_r[12:8] <= rx_now[4:0];
                        cstate        <= CMD_WR_A1;
                    end

                    CMD_WR_A1: begin
                        waddr_r[7:0] <= rx_now;
                        cstate       <= CMD_WR_D;
                    end

                    CMD_WR_D: begin
                        cm_waddr  <= waddr_r;
                        cm_wdata  <= rx_now;
                        cstate    <= CMD_IDLE;
                    end

                    CMD_RD_RESULT: begin
                        if (result_idx == 3'd7) begin
                            cstate <= CMD_IDLE;
                        end else begin
                            result_idx <= result_idx + 3'd1;
                            tx_byte    <= spins_out[(result_idx + 3'd1)*8 +: 8];
                        end
                    end

                    CMD_RD_ENERGY: begin
                        if (energy_idx == 2'd3) begin
                            cstate <= CMD_IDLE;
                        end else begin
                            energy_idx <= energy_idx + 2'd1;
                            tx_byte    <= energy[(energy_idx + 2'd1)*8 +: 8];
                        end
                    end

                    default: cstate <= CMD_IDLE;
                endcase
            end
        end
    end

    always_ff @(posedge sck or posedge rst) begin
        if (rst) begin
            cm_we_tog <= 1'b0;
            start_tog <= 1'b0;
        end else if (byte_now) begin
            if (cstate == CMD_IDLE && rx_now == CMD_START)
                start_tog <= ~start_tog;
            if (cstate == CMD_WR_D)
                cm_we_tog <= ~cm_we_tog;
        end
    end

    pulse_sync #(.SRC_IS_TOGGLE(1'b1)) u_cm_we_sync (
        .src_clk   (1'b0),
        .src_rst   (1'b0),
        .src_pulse (cm_we_tog),
        .dst_clk   (clk),
        .dst_rst   (rst),
        .dst_pulse (cm_we)
    );

    pulse_sync #(.SRC_IS_TOGGLE(1'b1)) u_start_sync (
        .src_clk   (1'b0),
        .src_rst   (1'b0),
        .src_pulse (start_tog),
        .dst_clk   (clk),
        .dst_rst   (rst),
        .dst_pulse (start)
    );
endmodule
