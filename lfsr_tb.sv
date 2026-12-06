`timescale 1ns/1ps

module lfsr_tb;

    localparam logic [15:0] SEED         = 16'hACE1;
    localparam logic [15:0] POLY         = 16'hCA44;
    localparam int          FULL_PERIOD  = 65535;
    localparam int          ONES_PER_BIT = 32768;
    localparam time         CLK_PERIOD   = 10ns;

    bit          clk = 1'b0;
    logic        rst;
    logic        en;
    logic [15:0] rng;

    always #(CLK_PERIOD/2) clk = ~clk;

    lfsr dut (
        .clk (clk),
        .rst (rst),
        .en  (en),
        .rng (rng)
    );

    bit visited [0:65535];
    int ones    [0:15];

    function automatic logic [15:0] lfsr_next(logic [15:0] state);
        return (state >> 1) ^ (state[0] ? POLY : 16'h0000);
    endfunction : lfsr_next

    function automatic void check(string name, logic [15:0] got, logic [15:0] exp);
        if (got !== exp) begin
            $error("[%0t] %s: expected %04x, got %04x", $time, name, exp, got);
            $error("TB Error: Verification Failed");
            $fatal;
        end
    endfunction : check

    function automatic void fail(string msg);
        $error("[%0t] %s", $time, msg);
        $error("TB Error: Verification Failed");
        $fatal;
    endfunction : fail

    task automatic test_reset_seed();
        logic [15:0] prev_val;

        rst <= 1'b0;
        repeat (4) @(negedge clk);
        if (rng === SEED)
            fail("state is still the seed after 4 free-running cycles");

        prev_val = rng;
        rst <= 1'b1;
        #1;
        if (rng !== prev_val)
            fail($sformatf("reset is not synchronous: rng changed from %04x to %04x with no clock edge",
                           prev_val, rng));

        @(negedge clk);
        check("T1 reset -> seed", rng, SEED);

        rst <= 1'b0;
        @(negedge clk);
        check("T1 post-reset advance", rng, lfsr_next(SEED));

        $display("T1 PASS: synchronous active-high reset loads %04x in one cycle.", SEED);
    endtask : test_reset_seed

    task automatic test_no_x_after_reset();
        rst <= 1'b1;
        @(negedge clk);
        if ($isunknown(rng))
            fail($sformatf("rng is %b immediately after reset", rng));

        rst <= 1'b0;
        repeat (32) begin
            @(negedge clk);
            if ($isunknown(rng))
                fail($sformatf("rng went unknown (%b) while free running", rng));
        end

        $display("T2 PASS: rng is fully known after reset and stays known.");
    endtask : test_no_x_after_reset

    task automatic test_reset_held();
        rst <= 1'b1;
        repeat (5) begin
            @(negedge clk);
            check("T3 reset held", rng, SEED);
        end

        rst <= 1'b0;
        @(negedge clk);
        check("T3 release", rng, lfsr_next(SEED));

        $display("T3 PASS: rng holds at the seed for as long as rst is asserted.");
    endtask : test_reset_held

    task automatic test_full_period();
        logic [15:0] shadow;
        int          idx;

        foreach (visited[i]) visited[i] = 1'b0;
        foreach (ones[i])    ones[i]    = 0;

        rst <= 1'b1;
        @(negedge clk);
        rst <= 1'b0;
        check("T4 sweep start", rng, SEED);

        shadow        = SEED;
        visited[SEED] = 1'b1;
        for (int b = 0; b < 16; b++) if (SEED[b]) ones[b]++;

        $display("T4 : sweeping %0d cycles...", FULL_PERIOD);

        for (int i = 1; i <= FULL_PERIOD; i++) begin
            @(negedge clk);

            shadow = lfsr_next(shadow);

            check($sformatf("T4 cycle %0d", i), rng, shadow);

            if (i < FULL_PERIOD) begin
                if (rng === 16'h0000)
                    fail($sformatf("cycle %0d: LFSR entered the 0x0000 lockup state", i));

                idx = int'(rng);
                if (visited[idx])
                    fail($sformatf("cycle %0d: state %04x repeats early - period is shorter than %0d",
                                   i, rng, FULL_PERIOD));
                visited[idx] = 1'b1;

                for (int b = 0; b < 16; b++) if (rng[b]) ones[b]++;
            end
        end

        if (rng !== SEED)
            fail($sformatf("not maximal length: after %0d cycles state is %04x, expected seed %04x",
                           FULL_PERIOD, rng, SEED));

        for (int s = 1; s <= 65535; s++)
            if (!visited[s])
                fail($sformatf("state %04x was never visited - sequence is not maximal length", s[15:0]));

        for (int b = 0; b < 16; b++)
            if (ones[b] != ONES_PER_BIT)
                fail($sformatf("bit %0d was 1 on %0d of %0d states, expected %0d",
                               b, ones[b], FULL_PERIOD, ONES_PER_BIT));

        $display("T4 PASS: maximal length confirmed - all %0d nonzero states visited exactly once,",
                 FULL_PERIOD);
        $display("         0x0000 never entered, and every bit is 1 on exactly %0d states.",
                 ONES_PER_BIT);
    endtask : test_full_period

    task automatic test_reseed_midstream();
        logic [15:0] shadow;
        int          n;

        for (int trial = 0; trial < 20; trial++) begin
            rst <= 1'b1;
            @(negedge clk);
            rst <= 1'b0;
            check($sformatf("T5 trial %0d reseed", trial), rng, SEED);

            shadow = SEED;
            n      = $urandom_range(1, 1000);

            repeat (n) begin
                @(negedge clk);
                shadow = lfsr_next(shadow);
                check($sformatf("T5 trial %0d midstream", trial), rng, shadow);
            end
        end

        $display("T5 PASS: 20 mid-stream re-seeds at random offsets all recovered cleanly.");
    endtask : test_reseed_midstream

    initial begin
        en  <= 1'b1;
        rst <= 1'b1;
        repeat (2) @(negedge clk);

        $display("================================================");
        $display(" lfsr_tb : 16-bit Galois LFSR");
        $display("   seed = %04x   mask = %04x", SEED, POLY);
        $display("================================================");

        test_reset_seed();
        test_no_x_after_reset();
        test_reset_held();
        test_full_period();
        test_reseed_midstream();

        $display("================================================");
        $display(" lfsr_tb: ALL CHECKS PASSED");
        $display("================================================");
        $finish;
    end
endmodule : lfsr_tb
