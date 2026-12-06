`timescale 1ns/1ps

module field_tb;

    localparam int  NUM_SPINS   = 64;
    localparam int  NUM_PBITS   = 16;
    localparam int  NUM_BATCHES = NUM_SPINS / NUM_PBITS;
    localparam int  H_BASE      = 4096;
    localparam time CLK_PERIOD  = 10ns;

    bit clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    logic rst;
    logic hload_req, hload_done;
    logic load_req, load_done;
    logic [1:0] batch_sel;
    logic prop_req, prop_init, prop_done;
    logic sweep_en, update_done;
    logic [7:0] beta;
    logic signed [NUM_PBITS*8-1:0] rand8_flat;
    logic [12:0] cm_raddr;
    logic signed [7:0] cm_rdata;
    logic [NUM_SPINS-1:0] spins_out;

    logic we;
    logic [12:0] waddr;
    logic signed [7:0] wdata;

    coupling_mem u_mem (
        .clk(clk), .we(we), .waddr(waddr), .wdata(wdata),
        .raddr(cm_raddr), .rdata(cm_rdata)
    );

    pbit_array #(.NUM_SPINS(NUM_SPINS), .NUM_PBITS(NUM_PBITS)) dut (
        .clk(clk), .rst(rst),
        .hload_req(hload_req), .hload_done(hload_done),
        .load_req(load_req), .batch_sel(batch_sel), .load_done(load_done),
        .prop_req(prop_req), .prop_init(prop_init), .prop_done(prop_done),
        .sweep_en(sweep_en), .update_done(update_done),
        .beta(beta), .rand8_flat(rand8_flat),
        .cm_raddr(cm_raddr), .cm_rdata(cm_rdata),
        .spins_out(spins_out)
    );

    int jq [0:NUM_SPINS-1][0:NUM_SPINS-1];
    int hq [0:NUM_SPINS-1];
    int errors = 0;
    int tb_seed = 2026;

    task automatic fail(string m);
        errors++;
        $display("  FAIL: %s", m);
    endtask

    function automatic int ref_field(int i);
        int acc;
        acc = hq[i];
        for (int j = 0; j < NUM_SPINS; j++)
            acc = acc + (spins_out[j] ? jq[i][j] : -jq[i][j]);
        return acc;
    endfunction

    task automatic check_all(string tag);
        int bad;
        bad = 0;
        for (int i = 0; i < NUM_SPINS; i++) begin
            int got, exp;
            got = dut.field[i];
            exp = ref_field(i);
            if (got !== exp) begin
                bad++;
                if (bad <= 3)
                    $display("    spin %0d: field=%0d expected=%0d", i, got, exp);
            end
        end
        if (bad) fail($sformatf("%s: %0d of %0d fields wrong", tag, bad, NUM_SPINS));
    endtask

    task automatic load_mem();
        for (int i = 0; i < NUM_SPINS; i++)
            for (int j = 0; j < NUM_SPINS; j++) begin
                we <= 1'b1; waddr <= 13'(i*NUM_SPINS + j); wdata <= 8'(jq[i][j]);
                @(negedge clk);
            end
        for (int i = 0; i < NUM_SPINS; i++) begin
            we <= 1'b1; waddr <= 13'(H_BASE + i); wdata <= 8'(hq[i]);
            @(negedge clk);
        end
        we <= 1'b0;
        @(negedge clk);
    endtask

    task automatic do_init();
        hload_req <= 1'b1; @(negedge clk); hload_req <= 1'b0;
        while (!hload_done) @(negedge clk);
        @(negedge clk);
        for (int b = 0; b < NUM_BATCHES; b++) begin
            batch_sel <= 2'(b);
            load_req  <= 1'b1; @(negedge clk); load_req <= 1'b0;
            while (!load_done) @(negedge clk);
            @(negedge clk);
            prop_init <= 1'b1;
            prop_req  <= 1'b1; @(negedge clk); prop_req <= 1'b0;
            while (!prop_done) @(negedge clk);
            @(negedge clk);
            prop_init <= 1'b0;
        end
    endtask

    task automatic do_batch(int b);
        batch_sel <= 2'(b);
        @(negedge clk);
        sweep_en <= 1'b1; @(negedge clk); sweep_en <= 1'b0;
        while (!update_done) @(negedge clk);
        @(negedge clk);
        load_req <= 1'b1; @(negedge clk); load_req <= 1'b0;
        while (!load_done) @(negedge clk);
        @(negedge clk);
        prop_req <= 1'b1; @(negedge clk); prop_req <= 1'b0;
        while (!prop_done) @(negedge clk);
        @(negedge clk);
    endtask

    initial begin
        void'($urandom(tb_seed));
        rst = 1'b1; we = 1'b0; waddr = '0; wdata = '0;
        hload_req = 0; load_req = 0; prop_req = 0; prop_init = 0;
        sweep_en = 0; batch_sel = '0; beta = 8'h20; rand8_flat = '0;
        repeat (4) @(negedge clk);
        rst = 1'b0;
        repeat (4) @(negedge clk);

        $display("================================================");
        $display(" field_tb : incremental local-field invariant");
        $display("================================================");

        for (int i = 0; i < NUM_SPINS; i++) begin
            for (int j = 0; j < NUM_SPINS; j++) jq[i][j] = $signed(8'($urandom));
            hq[i] = $signed(8'($urandom));
        end
        load_mem();

        do_init();
        check_all("after init");
        if (errors == 0) $display("T1 PASS: all %0d fields correct after initialisation.", NUM_SPINS);

        for (int s = 0; s < 3; s++) begin
            for (int b = 0; b < NUM_BATCHES; b++) begin
                for (int k = 0; k < NUM_PBITS; k++)
                    rand8_flat[k*8 +: 8] = 8'($urandom);
                beta = 8'($urandom);
                do_batch(b);
                check_all($sformatf("sweep %0d batch %0d", s, b));
            end
        end
        if (errors == 0)
            $display("T2 PASS: invariant held through 3 sweeps x %0d batches (%0d full checks).",
                     NUM_BATCHES, 1 + 3*NUM_BATCHES);

        $display("================================================");
        if (errors == 0) $display(" field_tb: ALL CHECKS PASSED");
        else             $display(" field_tb: %0d CHECK(S) FAILED", errors);
        $display("================================================");
        $finish;
    end
endmodule : field_tb
