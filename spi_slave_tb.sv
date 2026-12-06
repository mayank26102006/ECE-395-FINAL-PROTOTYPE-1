`timescale 1ns/1ps

module spi_slave_tb;

    localparam time CLK_PERIOD = 40ns;
    localparam time SCK_PERIOD = 160ns;

    bit clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    logic rst;
    logic sck, mosi, cs_n;
    logic miso;

    logic              cm_we;
    logic [12:0]       cm_waddr;
    logic signed [7:0] cm_wdata;
    logic              start;
    logic              anneal_done;
    logic [63:0]       spins_out;
    logic              energy_valid, energy_busy;
    logic signed [31:0] energy;

    spi_slave dut (
        .clk(clk), .rst(rst),
        .sck(sck), .mosi(mosi), .miso(miso), .cs_n(cs_n),
        .cm_we(cm_we), .cm_waddr(cm_waddr), .cm_wdata(cm_wdata),
        .start(start), .anneal_done(anneal_done),
        .spins_out(spins_out),
        .energy_valid(energy_valid), .energy_busy(energy_busy), .energy(energy)
    );

    int errors = 0;
    task automatic fail(string msg);
        errors++;
        $display("  FAIL: %s", msg);
    endtask

    int   we_count, start_count;
    logic [12:0]       last_waddr;
    logic signed [7:0] last_wdata;
    always @(posedge clk) begin
        if (!rst) begin
            if (cm_we) begin
                we_count   <= we_count + 1;
                last_waddr <= cm_waddr;
                last_wdata <= cm_wdata;
            end
            if (start) start_count <= start_count + 1;
        end
    end

    task automatic spi_open();
        cs_n = 1'b0;
        #(SCK_PERIOD);
    endtask

    task automatic spi_byte(input logic [7:0] tx, output logic [7:0] rx);
        for (int i = 7; i >= 0; i--) begin
            mosi = tx[i];
            #(SCK_PERIOD/2);
            rx[i] = miso;
            sck   = 1'b1;
            #(SCK_PERIOD/2);
            sck   = 1'b0;
        end
    endtask

    task automatic spi_close();
        #(SCK_PERIOD);
        cs_n = 1'b1;
        #(SCK_PERIOD*2);
    endtask

    logic [7:0] rsp [0:15];
    logic [7:0] junk;

    task automatic spi_cmd(input logic [7:0] cmd, input int n);
        logic [7:0] b;
        spi_open();
        spi_byte(cmd, b);
        for (int i = 0; i < n; i++) begin
            spi_byte(8'h00, b);
            rsp[i] = b;
        end
        spi_close();
    endtask

    initial begin
        rst = 1'b1; sck = 1'b0; mosi = 1'b0;
        anneal_done = 1'b0; spins_out = '0;
        energy_valid = 1'b0; energy_busy = 1'b0; energy = '0;
        we_count = 0; start_count = 0;

        cs_n = 1'b0;
        repeat (4) @(posedge clk);
        cs_n = 1'b1;
        repeat (4) @(posedge clk);
        rst = 1'b0;
        repeat (4) @(posedge clk);

        $display("================================================");
        $display(" spi_slave_tb : FPGA SPI slave, mode 0, 6.25 MHz sck");
        $display("================================================");

        spi_open();
        spi_byte(8'h01, junk);
        spi_byte(8'h01, junk);
        spi_byte(8'h23, junk);
        spi_byte(8'h5A, junk);
        spi_close();
        repeat (20) @(posedge clk);
        if (we_count !== 1)                 fail($sformatf("T1 expected exactly 1 write pulse, got %0d", we_count));
        else if (last_waddr !== 13'h123)    fail($sformatf("T1 wrong address: expected 0x123, got 0x%0h", last_waddr));
        else if (last_wdata !== 8'h5A)      fail($sformatf("T1 wrong data: expected 0x5A, got 0x%0h", last_wdata));
        else $display("T1 PASS: WRITE delivered addr 0x123 = 0x5A as a single clk-domain pulse.");

        spi_open();
        spi_byte(8'h02, junk);
        spi_close();
        repeat (20) @(posedge clk);
        if (start_count !== 1) fail($sformatf("T2 expected exactly 1 start pulse, got %0d", start_count));
        else $display("T2 PASS: START produced exactly one clk-domain pulse.");

        anneal_done = 1'b0; energy_valid = 1'b1; energy_busy = 1'b0;
        repeat (20) @(posedge clk);
        spi_cmd(8'h03, 2);
        if (rsp[0] !== 8'h02 && rsp[1] !== 8'h02)
            fail($sformatf("T3 STATUS expected 0x02 (energy_valid) in a reply byte, got [0]=0x%02h [1]=0x%02h", rsp[0], rsp[1]));
        else $display("T3 PASS: STATUS returned 0x02 (energy_valid set).  [0]=0x%02h [1]=0x%02h", rsp[0], rsp[1]);

        spins_out = 64'hF0E1_D2C3_B4A5_9687;
        repeat (20) @(posedge clk);
        spi_cmd(8'h04, 9);
        $display("T4 READ_RESULT raw bytes: %02h %02h %02h %02h %02h %02h %02h %02h %02h",
                 rsp[0],rsp[1],rsp[2],rsp[3],rsp[4],rsp[5],rsp[6],rsp[7],rsp[8]);
        if (rsp[0] === 8'h87 || rsp[1] === 8'h87)
            $display("T4 PASS: first spin byte 0x87 present in the reply stream.");
        else
            fail("T4 no spin data came back on MISO");

        energy = 32'h1234_5678;
        repeat (20) @(posedge clk);
        spi_cmd(8'h05, 5);
        $display("T5 READ_ENERGY raw bytes: %02h %02h %02h %02h %02h",
                 rsp[0],rsp[1],rsp[2],rsp[3],rsp[4]);
        if (rsp[0] === 8'h78 || rsp[1] === 8'h78)
            $display("T5 PASS: first energy byte 0x78 present in the reply stream.");
        else
            fail("T5 no energy data came back on MISO");

        $display("================================================");
        if (errors == 0) $display(" spi_slave_tb: ALL CHECKS PASSED");
        else             $display(" spi_slave_tb: %0d CHECK(S) FAILED", errors);
        $display("================================================");
        $finish;
    end
endmodule : spi_slave_tb
