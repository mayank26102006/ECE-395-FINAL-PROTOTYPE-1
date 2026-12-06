`timescale 1ns/1ps

module energy_tb;

    localparam int  NUM_SPINS  = 64;
    localparam int  H_BASE     = NUM_SPINS * NUM_SPINS;
    localparam int  MEM_SIZE   = H_BASE + NUM_SPINS;
    localparam int  LATENCY    = MEM_SIZE + 3;

    localparam time CLK_PERIOD = 10ns;

    int tb_seed = 395;

    bit clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    logic                  rst;
    logic                  start;
    logic                  clear;
    logic [NUM_SPINS-1:0]  spins;

    logic                  we;
    logic [12:0]           waddr;
    logic signed [7:0]     wdata;

    logic [12:0]           raddr;
    logic signed [7:0]     rdata;

    logic                  busy;
    logic                  energy_valid;
    logic signed [31:0]    energy_out;

    coupling_mem u_mem (
        .clk   (clk),
        .we    (we),
        .waddr (waddr),
        .wdata (wdata),
        .raddr (raddr),
        .rdata (rdata)
    );

    energy #(
        .NUM_SPINS(NUM_SPINS)
    ) dut (
        .clk          (clk),
        .rst          (rst),
        .start        (start),
        .clear        (clear),
        .spins        (spins),
        .cm_raddr     (raddr),
        .cm_rdata     (rdata),
        .busy         (busy),
        .energy_valid (energy_valid),
        .energy       (energy_out)
    );

    int jq [0:NUM_SPINS-1][0:NUM_SPINS-1];
    int hq [0:NUM_SPINS-1];

    function automatic int ref_energy(logic [NUM_SPINS-1:0] m);
        int sum = 0;
        for (int i = 0; i < NUM_SPINS; i++) begin
            for (int j = 0; j < NUM_SPINS; j++)
                sum += (m[i] == m[j]) ? jq[i][j] : -jq[i][j];
            sum += 2 * (m[i] ? hq[i] : -hq[i]);
        end
        return -sum;
    endfunction : ref_energy

    function automatic void fail(string msg);
        $error("[%0t] %s", $time, msg);
        $error("TB Error: Verification Failed");
        $fatal;
    endfunction : fail

    function automatic void check(string name, int got, int exp);
        if (got !== exp)
            fail($sformatf("%s: expected %0d, got %0d", name, exp, got));
    endfunction : check

    task automatic load_mem();
        for (int a = 0; a < MEM_SIZE; a++) begin
            we    <= 1'b1;
            waddr <= 13'(a);
            wdata <= (a < H_BASE) ? 8'(jq[a / NUM_SPINS][a % NUM_SPINS])
                                  : 8'(hq[a - H_BASE]);
            @(negedge clk);
        end
        we <= 1'b0;
        @(negedge clk);
    endtask : load_mem

    task automatic fill(int jval, int hval);
        foreach (jq[i, j]) jq[i][j] = jval;
        foreach (hq[i])    hq[i]    = hval;
    endtask : fill

    task automatic run_and_check(string name, logic [NUM_SPINS-1:0] m);
        int cycles = 0;
        spins <= m;
        start <= 1'b1;
        @(negedge clk);
        start <= 1'b0;
        if (!busy)          fail($sformatf("%s: busy did not rise after start", name));
        if (energy_valid)   fail($sformatf("%s: energy_valid still high after start", name));
        cycles = 1;
        while (!energy_valid) begin
            @(negedge clk);
            cycles++;
            if (cycles > LATENCY + 10)
                fail($sformatf("%s: energy_valid never rose", name));
        end
        check({name, " latency"}, cycles, LATENCY);
        if (busy) fail($sformatf("%s: busy still high when energy_valid rose", name));
        check(name, energy_out, ref_energy(m));
    endtask : run_and_check

    function automatic logic [NUM_SPINS-1:0] rand_spins();
        return {$urandom, $urandom};
    endfunction : rand_spins

    task automatic test_zero();
        fill(0, 0);
        load_mem();
        run_and_check("T1 zero, all +1", '1);
        run_and_check("T1 zero, random", rand_spins());
        check("T1 zero value", energy_out, 0);
        $display("T1 PASS: all-zero J/h gives energy 0.");
    endtask : test_zero

    task automatic test_three_spin();
        logic [NUM_SPINS-1:0] m;

        int exp_e [8] = '{0, -2, 0, 2, 2, 0, -2, 0};

        fill(0, 0);
        jq[0][1] = 16;  jq[1][0] = 16;
        jq[1][2] = -16; jq[2][1] = -16;
        load_mem();

        for (int k = 0; k < 8; k++) begin
            m    = rand_spins();
            m[0] = ~k[2];
            m[1] = ~k[1];
            m[2] = ~k[0];
            run_and_check($sformatf("T2 state %0d", k), m);
            check($sformatf("T2 state %0d vs table", k), energy_out, 32 * exp_e[k]);
        end
        $display("T2 PASS: 3-spin table matches ising.py checkpoint 1 (x32).");
    endtask : test_three_spin

    task automatic test_random();
        for (int trial = 0; trial < 3; trial++) begin
            for (int i = 0; i < NUM_SPINS; i++) begin
                jq[i][i] = 0;
                for (int j = i + 1; j < NUM_SPINS; j++) begin
                    jq[i][j] = $signed(8'($urandom));
                    jq[j][i] = jq[i][j];
                end
                hq[i] = $signed(8'($urandom));
            end
            load_mem();
            for (int s = 0; s < 10; s++)
                run_and_check($sformatf("T3 trial %0d spins %0d", trial, s), rand_spins());
        end
        $display("T3 PASS: 3 random problems x 10 spin vectors match the reference model.");
    endtask : test_random

    task automatic test_extremes();
        fill(-128, -128);
        load_mem();
        run_and_check("T4 -128, all +1", '1);
        check("T4 -128 value", energy_out, 4096 * 128 + 2 * 64 * 128);
        run_and_check("T4 -128, random", rand_spins());

        fill(127, 127);
        load_mem();
        run_and_check("T4 +127, all +1", '1);
        check("T4 +127 value", energy_out, -(4096 * 127 + 2 * 64 * 127));
        run_and_check("T4 +127, all -1", '0);
        $display("T4 PASS: extreme +127/-128 values, no accumulator overflow.");
    endtask : test_extremes

    task automatic test_control();
        logic [NUM_SPINS-1:0] m;
        int expected;

        expected = energy_out;
        clear <= 1'b1;
        @(negedge clk);
        clear <= 1'b0;
        if (energy_valid) fail("T5 clear did not drop energy_valid");
        check("T5 value kept after clear", energy_out, expected);

        m = rand_spins();
        spins <= m;
        start <= 1'b1;
        @(negedge clk);
        start <= 1'b0;
        repeat (100) @(negedge clk);
        start <= 1'b1;
        @(negedge clk);
        start <= 1'b0;
        repeat (LATENCY - 103) @(negedge clk);
        if (energy_valid) fail("T5 finished early");
        @(negedge clk);
        if (!energy_valid) fail("T5 mid-run start disturbed the latency");
        check("T5 mid-run start value", energy_out, ref_energy(m));
        @(negedge clk);
        if (busy) fail("T5 mid-run start was queued as a second run");

        repeat (20) @(negedge clk);
        if (!energy_valid) fail("T5 energy_valid did not hold");

        if (raddr !== 13'd0) fail("T5 cm_raddr not 0 while idle");

        $display("T5 PASS: clear, ignored mid-run start, hold, and idle address all correct.");
    endtask : test_control

    task automatic test_abort();
        logic [NUM_SPINS-1:0] m1, m2;
        int cycles;

        for (int i = 0; i < NUM_SPINS; i++) begin
            jq[i][i] = 0;
            for (int j = i + 1; j < NUM_SPINS; j++) begin
                jq[i][j] = $signed(8'($urandom));
                jq[j][i] = jq[i][j];
            end
            hq[i] = $signed(8'($urandom));
        end
        load_mem();

        m1 = rand_spins();
        m2 = rand_spins();
        if (m1 == m2) m2 = ~m1;

        spins <= m1;
        start <= 1'b1;
        @(negedge clk);
        start <= 1'b0;
        repeat (500) @(negedge clk);
        if (!busy) fail("T6 run ended far too early");
        clear <= 1'b1;
        @(negedge clk);
        clear <= 1'b0;
        @(negedge clk);
        if (busy)         fail("T6 clear did not abort the run in flight");
        if (energy_valid) fail("T6 energy_valid high after abort");
        if (raddr !== 13'd0) fail("T6 cm_raddr not parked at 0 after abort");

        repeat (LATENCY + 20) @(negedge clk);
        if (energy_valid) fail("T6 aborted run completed anyway");
        if (busy)         fail("T6 still busy long after abort");

        run_and_check("T6 run after abort", m2);

        spins <= m1;
        start <= 1'b1;
        clear <= 1'b1;
        @(negedge clk);
        start <= 1'b0;
        clear <= 1'b0;
        @(negedge clk);
        if (busy)         fail("T6 simultaneous start+clear started a run");
        if (energy_valid) fail("T6 simultaneous start+clear left energy_valid high");
        run_and_check("T6 run after simultaneous start+clear", m1);

        $display("T6 PASS: clear aborts a run in flight, wins over a same-cycle start, and the unit recovers.");
    endtask : test_abort

    initial begin
        void'($urandom(tb_seed));
        rst   <= 1'b1;
        start <= 1'b0;
        clear <= 1'b0;
        we    <= 1'b0;
        waddr <= '0;
        wdata <= '0;
        spins <= '0;
        repeat (2) @(negedge clk);
        rst <= 1'b0;
        @(negedge clk);

        $display("================================================");
        $display(" energy_tb : streaming Ising energy, %0d spins", NUM_SPINS);
        $display("================================================");

        test_zero();
        test_three_spin();
        test_random();
        test_extremes();
        test_control();
        test_abort();

        $display("================================================");
        $display(" energy_tb: ALL CHECKS PASSED");
        $display("================================================");
        $finish;
    end
endmodule : energy_tb
