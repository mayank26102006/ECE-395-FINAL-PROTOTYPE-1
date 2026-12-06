`timescale 1ns/1ps

module sudoku_tb;

    localparam int  N          = 4;
    localparam int  NUM_SPINS  = 64;
    localparam int  H_BASE     = 4096;
    localparam int  MEM_SIZE   = 4160;
    localparam time CLK_PERIOD = 40ns;
    localparam time SCK_PERIOD = 160ns;

    bit clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    logic rst, sck, mosi, cs_n;
    logic miso;

    ising_top dut (
        .clk(clk), .rst(rst),
        .sck(sck), .mosi(mosi), .miso(miso), .cs_n(cs_n)
    );

    int errors = 0;
    task automatic fail(string msg);
        errors++;
        $display("  FAIL: %s", msg);
    endtask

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

    task automatic cmd_write(input int addr, input logic [7:0] data);
        spi_open();
        spi_byte(8'h01, junk);
        spi_byte(8'(addr >> 8), junk);
        spi_byte(8'(addr & 'hFF), junk);
        spi_byte(data, junk);
        spi_close();
    endtask

    int jq [0:NUM_SPINS-1][0:NUM_SPINS-1];
    int hq [0:NUM_SPINS-1];
    logic [NUM_SPINS-1:0] clue_spin;

    function automatic int ref_energy(logic [NUM_SPINS-1:0] m);
        int sum = 0;
        for (int i = 0; i < NUM_SPINS; i++) begin
            for (int j = 0; j < NUM_SPINS; j++)
                sum += (m[i] == m[j]) ? jq[i][j] : -jq[i][j];
            sum += 2 * (m[i] ? hq[i] : -hq[i]);
        end
        return -sum;
    endfunction

    function automatic int l0(input int r, input int c);
        return (r + c) % N;
    endfunction

    function automatic int spin_of(input int r, input int c, input int d);
        return (((d - l0(r,c)) % N + N) % N) * 16 + N*r + c;
    endfunction

    int fd, a, v, rc;
    string mem_path;

    task automatic load_problem();
        int nread = 0;
        for (int i = 0; i < NUM_SPINS; i++) begin
            hq[i] = 0;
            for (int j = 0; j < NUM_SPINS; j++) jq[i][j] = 0;
        end
        clue_spin = '0;

        fd = $fopen(mem_path, "r");
        if (fd == 0) begin
            $display("FATAL: cannot open %0s", mem_path);
            $fatal(1);
        end
        while (!$feof(fd)) begin
            rc = $fscanf(fd, "%d %h\n", a, v);
            if (rc != 2) break;
            cmd_write(a, 8'(v));
            begin
                int sv;
                sv = (v >= 128) ? v - 256 : v;
                if (a < H_BASE) jq[a / NUM_SPINS][a % NUM_SPINS] = sv;
                else begin
                    hq[a - H_BASE] = sv;
                    if (sv == -16) clue_spin[a - H_BASE] = 1'b1;
                end
            end
            nread++;
            if ((nread % 1000) == 0)
                $display("   ... %0d/%0d bytes loaded over SPI (t = %0t)", nread, MEM_SIZE, $time);
        end
        $fclose(fd);
        if (nread != MEM_SIZE)
            fail($sformatf("expected %0d bytes in %0s, read %0d", MEM_SIZE, mem_path, nread));
        $display("Loaded %0d bytes of J/h over SPI (%0d clue spins).", nread, $countones(clue_spin));
    endtask

    logic [NUM_SPINS-1:0] spins;
    logic signed [31:0]   energy_rd;
    int grid [0:N-1][0:N-1];
    int ndig [0:N-1][0:N-1];

    task automatic decode_grid();
        for (int r = 0; r < N; r++)
            for (int c = 0; c < N; c++) begin
                grid[r][c] = 0;
                ndig[r][c] = 0;
                for (int d = 0; d < N; d++)
                    if (spins[spin_of(r,c,d)]) begin
                        ndig[r][c]++;
                        grid[r][c] = d + 1;
                    end
            end
    endtask

    function automatic bit grid_ok();
        bit ok;
        ok = 1'b1;
        for (int r = 0; r < N; r++)
            for (int c = 0; c < N; c++)
                if (ndig[r][c] != 1) ok = 1'b0;
        for (int i = 0; i < N; i++) begin
            int rseen [0:N];
            int cseen [0:N];
            for (int d = 0; d <= N; d++) begin rseen[d] = 0; cseen[d] = 0; end
            for (int k = 0; k < N; k++) begin
                if (ndig[i][k] == 1) rseen[grid[i][k]]++;
                if (ndig[k][i] == 1) cseen[grid[k][i]]++;
            end
            for (int d = 1; d <= N; d++)
                if (rseen[d] != 1 || cseen[d] != 1) ok = 1'b0;
        end
        for (int i = 0; i < NUM_SPINS; i++)
            if (clue_spin[i] && !spins[i]) ok = 1'b0;
        grid_ok = ok;
    endfunction

    task automatic print_clues();
        string line;
        $display("   Puzzle (clues only):");
        for (int r = 0; r < N; r++) begin
            line = "      ";
            for (int c = 0; c < N; c++) begin
                int shown;
                shown = 0;
                for (int d = 0; d < N; d++)
                    if (clue_spin[spin_of(r,c,d)]) shown = d + 1;
                if (shown != 0) line = {line, $sformatf("[%0d]", shown)};
                else            line = {line, " . "};
            end
            $display("%0s", line);
        end
    endtask

    task automatic print_grid(string title);
        string line;
        $display("   %0s", title);
        for (int r = 0; r < N; r++) begin
            line = "      ";
            for (int c = 0; c < N; c++) begin
                if (ndig[r][c] == 1) line = {line, $sformatf(" %0d ", grid[r][c])};
                else if (ndig[r][c] == 0) line = {line, " . "};
                else line = {line, " * "};
            end
            $display("%0s", line);
        end
    endtask

    localparam int MAX_ATTEMPTS = 8;
    int  poll, attempt;
    logic [7:0] status;
    bit  done, solved;

    initial begin
        if (!$value$plusargs("mem=%s", mem_path)) mem_path = "mem.txt";

        rst = 1'b1; sck = 1'b0; mosi = 1'b0;

        cs_n = 1'b0;
        repeat (4) @(posedge clk);
        cs_n = 1'b1;
        repeat (4) @(posedge clk);
        rst = 1'b0;
        repeat (10) @(posedge clk);

        $display("================================================");
        $display(" sudoku_tb : full machine, 4x4 Latin square");
        $display("   clk %0.1f MHz, sck %0.2f MHz", 1000.0/CLK_PERIOD, 1000.0/SCK_PERIOD);
        $display("================================================");

        load_problem();

        print_clues();

        solved = 1'b0;
        for (attempt = 1; attempt <= MAX_ATTEMPTS && !solved; attempt++) begin
            $display("---- attempt %0d (t = %0t) ----", attempt, $time);
            spi_open();
            spi_byte(8'h02, junk);
            spi_close();

            done = 1'b0;
            for (poll = 0; poll < 2000 && !done; poll++) begin
                #(200us);
                spi_cmd(8'h03, 1);
                status = rsp[0];
                if (status[1]) done = 1'b1;
            end
            if (!done) begin
                fail($sformatf("energy_valid never rose (last STATUS = 0x%02h)", status));
                attempt = MAX_ATTEMPTS + 1;
            end else begin
                $display("   anneal done after %0d polls, reading back ...", poll);
                spi_cmd(8'h04, 8);
                for (int i = 0; i < 8; i++) spins[i*8 +: 8] = rsp[i];
                spi_cmd(8'h05, 4);
                energy_rd = {rsp[3], rsp[2], rsp[1], rsp[0]};
                decode_grid();
                $display("   spins = 0x%016h", spins);
                solved = grid_ok();
                if (solved)
                    $display("   STATUS=0x%02h  energy=%0d  -> VALID SQUARE", status, energy_rd);
                else
                    $display("   STATUS=0x%02h  energy=%0d  -> not yet valid", status, energy_rd);
                if (!solved) print_grid("partial:");
            end
        end

        $display("");
        print_grid("Final grid:");
        $display("");

        begin
            int bad;
            bad = 0;
            for (int r = 0; r < N; r++)
                for (int c = 0; c < N; c++)
                    if (ndig[r][c] != 1) bad++;
            if (bad) fail($sformatf("C1 %0d cell(s) do not hold exactly one digit", bad));
            else $display("C1 PASS: all 16 cells hold exactly one digit.");
        end

        begin
            int bad;
            bad = 0;
            for (int r = 0; r < N; r++) begin
                int seen [0:N];
                for (int d = 0; d <= N; d++) seen[d] = 0;
                for (int c = 0; c < N; c++) if (ndig[r][c] == 1) seen[grid[r][c]]++;
                for (int d = 1; d <= N; d++) if (seen[d] != 1) bad++;
            end
            if (bad) fail($sformatf("C2 %0d row/digit violation(s)", bad));
            else $display("C2 PASS: every row holds 1..4 exactly once.");
        end

        begin
            int bad;
            bad = 0;
            for (int c = 0; c < N; c++) begin
                int seen [0:N];
                for (int d = 0; d <= N; d++) seen[d] = 0;
                for (int r = 0; r < N; r++) if (ndig[r][c] == 1) seen[grid[r][c]]++;
                for (int d = 1; d <= N; d++) if (seen[d] != 1) bad++;
            end
            if (bad) fail($sformatf("C3 %0d column/digit violation(s)", bad));
            else $display("C3 PASS: every column holds 1..4 exactly once.");
        end

        begin
            int nclue, bad;
            nclue = 0; bad = 0;
            for (int i = 0; i < NUM_SPINS; i++)
                if (clue_spin[i]) begin
                    nclue++;
                    if (!spins[i]) bad++;
                end
            if (bad) fail($sformatf("C4 %0d of %0d clue spins are not set", bad, nclue));
            else $display("C4 PASS: all %0d clue cells still hold their clue digit.", nclue);
        end

        begin
            int exp_e;
            exp_e = ref_energy(spins);
            if (energy_rd !== exp_e)
                fail($sformatf("C5 energy mismatch: hardware %0d, reference %0d", energy_rd, exp_e));
            else $display("C5 PASS: hardware energy %0d matches the independent reference.", exp_e);
        end

        if (solved) $display("SOLVED on attempt %0d of %0d.", attempt-1, MAX_ATTEMPTS);
        else        fail($sformatf("no valid square after %0d attempts", MAX_ATTEMPTS));

        $display("================================================");
        if (errors == 0) $display(" sudoku_tb: ALL CHECKS PASSED -- the machine solved the puzzle");
        else             $display(" sudoku_tb: %0d CHECK(S) FAILED", errors);
        $display("================================================");
        $finish;
    end
endmodule : sudoku_tb
