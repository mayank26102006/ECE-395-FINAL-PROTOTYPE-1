
# latin_square.py — Function Reference

`latin_square.py` is a bit-accurate Python model of the 16-p-bit Ising machine solving a 4x4 Latin square. It encodes the puzzle as 64 one-hot spins, builds the J/h couplings, and anneals them with the exact arithmetic, tanh ROM, beta schedule, and LFSRs used in the RTL.

**Encoding:** spin `x[r,c,d] = 1` means cell `(r,c)` holds digit `d`. There are 48 "exactly one" groups: 16 cells, 16 row-digit pairs, and 16 column-digit pairs.

**Entry point:** `python latin_square.py` with no arguments runs `solve_shared_puzzles()`. With any arguments, it runs `main()`.

---

## RTL constant loaders

These read constants directly from the `.sv` files so the model can't drift from the hardware.

### `_read(name)`
Returns the text of a file in the script's directory.
```
return contents of HERE/name as UTF-8 text
```

### `load_tanh_rom()`
Parses `tanh_lut.sv` into a 256-entry array of signed Q1.7 values.
```
rom = 256 zeros
for each "rom[idx] = 8'hVV" line in tanh_lut.sv:
    v = hex VV
    rom[idx] = v - 256 if v >= 128 else v     # 8-bit two's complement -> signed
return rom
```

### `load_beta_rom()`
Parses the per-sweep beta schedule (unsigned Q4.4) from `anneal_ctrl.sv`.
```
pairs = all "beta_rom[idx] = 8'hVV" matches in anneal_ctrl.sv
rom = zeros(len(pairs))
for each (idx, VV): rom[idx] = hex VV
return rom
```

### `load_lfsr_seeds()`
Reads the `LFSR_SEEDS` table (one 16-bit seed per p-bit) from `ising_top.sv`.
```
block = text inside LFSR_SEEDS = '{ ... }
return [hex value of every 16'hXXXX in block]
```

### `lfsr_sequence(seed=0xACE1)`
Generates the full 65,535-state cycle of the Galois LFSR in `lfsr.sv`, starting from `seed`. It asserts that the cycle is maximal length.
```
s = seed
for t in 0..65534:
    seq[t] = s
    s = (s >> 1) XOR (0xCA44 if s is odd else 0)
assert s == seed                     # came back around after 65535 steps
return seq
```

---

## Spin numbering

Spins are numbered so that each batch of 16 is itself a valid Latin square: batch `k` holds `(r, c, (L0[r][c] + k) mod 4)`. No two spins in the same batch share a group, so the 16 parallel p-bit updates never conflict.

### `spin_of(r, c, d)`
Maps (row, column, digit) to its hardware spin index, `batch*16 + cell`.
```
batch = (d - L0[r][c]) mod 4
return batch*16 + 4*r + c
```

### `rcd_of(i)`
The inverse of `spin_of`: spin index → (row, column, digit).
```
batch, cell = divmod(i, 16)
r, c = divmod(cell, 4)
return r, c, (L0[r][c] + batch) mod 4
```

### `build_groups()`
Builds the 48 "exactly one" constraint groups as lists of spin indices.
```
groups = []
for each (r, c): add [spin_of(r,c,d) for d in 0..3]     # each cell has one digit
for each (r, d): add [spin_of(r,c,d) for c in 0..3]     # each digit once per row
for each (c, d): add [spin_of(r,c,d) for r in 0..3]     # each digit once per column
return groups
```

---

## Problem construction

### `build_qubo(clues, A=1.0, B=4.0)`
Builds the QUBO matrix `Q` and constant so that `f(x) = xᵀQx + const` is zero exactly when every group has a single 1. Each clue gets a reward of `-B`.
```
Q = 64x64 zeros; const = 0
for each group:                      # A*(sum x - 1)^2 expanded, using x^2 = x
    for i in group:
        Q[i,i] -= A
        for j in group, j != i: Q[i,j] += A
    const += A
for each clue (r,c) -> d:
    Q[spin_of(r,c,d), spin_of(r,c,d)] -= B
return Q, const
```

### `qubo_to_ising(Q)`
Converts the QUBO to Ising form with the substitution `x = (1 + m)/2`.
```
h = -0.5 * (row sums of Q)
J = -0.5 * Q, with the diagonal set to 0
return J, h
```

### `make_problem(clues, A, B, scale)`
Builds the full problem description: float and Q4.4 versions of J and h, plus a flag saying whether Q4.4 represents them exactly.
```
Q, const = build_qubo(clues, A, B)
J, h = qubo_to_ising(Q * scale)
Jq, hq = to_q44(J), to_q44(h)
exact = (Jq == J*16) and (hq == h*16)
return {Q, const, J, h, Jq, hq, exact}
```

### `all_latin_squares()`
Lists all 576 valid 4x4 Latin squares by recursive row-by-row search.
```
rows = all 24 permutations of (0,1,2,3)
extend([]):
    if square has 4 rows: save it; return
    for row in rows:
        if row has no column clash with any earlier row:
            extend(square + [row])
return saved squares
```

### `square_to_m(sq)`
Converts a solved grid to its spin vector (+1 for the chosen digit in each cell, -1 everywhere else).
```
m = all -1
for each (r, c): m[spin_of(r, c, sq[r][c])] = +1
return m
```

### `completions(clues)`
Returns every valid square that agrees with all the clues.
```
return [sq in SQUARES if sq[r][c] == d for every clue (r,c)->d]
```

### `random_puzzle(rng, n_clues, unique=False)`
Picks a random valid square and reveals `n_clues` random cells, so the puzzle is always solvable. If `unique` is set, it retries until the puzzle has exactly one solution.
```
repeat up to 10000 times:
    sq = random square from SQUARES
    cells = n_clues random cell positions
    clues = {(r,c): sq[r][c] for those cells}
    if not unique or len(completions(clues)) == 1:
        return clues, sq
raise error
```

---

## Checking and display

### `is_solved(m, clue_spins)`
True if every group has exactly one active spin and every clue spin is active.
```
x = (m > 0) as 0/1
return all(G_MAT @ x == 1) and all(x[clue_spins] == 1)
```

### `grid_lines(m, clues)`
Renders the spin state as 4 text rows. Clue cells are shown in `[ ]`, an empty cell as `.`, and a cell with more than one digit as `*`.
```
for each row r:
    for each column c:
        ds = digits d with spin_of(r,c,d) active
        s = digit if exactly one, "." if none, "*" if several
        wrap s in [ ] if (r,c) is a clue
    join the row into one string
return the 4 strings
```

### `clue_lines(clues)`
Renders the starting puzzle as 4 text rows: clues as `[d]`, blanks as ` . `.
```
for each row: for each column: "[d]" if clue else " . "
```

### `broken_rules(m)`
Lists every group whose active-spin count isn't 1, with a readable label.
```
sums = G_MAT @ x
for each group g with sums[g] != 1:
    kind = g // 16  -> cell / row-digit / column-digit
    add "<label>: <count> set"
return list
```

---

## Sampler

### `beta_schedule(sweeps, beta_max)`
Returns the inverse-temperature schedule as both Q4.4 integers and floats. By default this is the RTL `beta_rom`. If `sweeps` or `beta_max` is set, it uses a linear ramp instead.
```
if sweeps and beta_max are both None:
    return BETA_ROM, BETA_ROM / 16
lin = linspace(0.05, beta_max or 3.0, sweeps or 200)
return clip(round(lin*16), 0, 255), lin
```

### `anneal(prob, clue_spins, cfg, run_seed)`
Runs one full anneal from the reset state (all spins -1). Returns the final spins, the first sweep at which the puzzle was solved (if any), and an optional per-sweep energy trace. By default it reproduces the RTL bit for bit.
```
t0 = random LFSR start offset
m = all -1
for each sweep s:
    if cfg.sequential:
        for i in 0..63: m[i] = update([i], s)
    else:
        for each batch b in 0..3:
            idx = spins b*16 .. b*16+15
            m[idx] = update(idx, s)          # all 16 read the pre-batch spins
    if not yet solved and is_solved(m): first = s + 1
    if cfg.trace: record energy
return m, first, trace
```

#### `rand8(pbits)` (nested in `anneal`)
Returns one signed 8-bit random value per p-bit. In LFSR mode it reads each p-bit's LFSR at the exact clock cycle the hardware would sample it. Otherwise it uses numpy.
```
if cfg.rng == "lfsr":
    t = (LFSR_PHASE[pbits] + t0 + draw * CYCLES_PER_BATCH) mod 65535
    v = low 8 bits of LFSR_SEQ[t], as signed
else:
    v = uniform random ints in [-128, 127]
draw += 1
return v
```

#### `update(idx, sweep)` (nested in `anneal`)
Computes the new value of each spin in `idx`. This is the core p-bit update.
```
r8 = rand8(idx mod 16)
if cfg.float_math:
    local = h[idx] + J[idx] @ m
    return +1 if tanh(beta * local) + noise > 0 else -1
else:                                        # same as pbit_unit.sv
    acc   = hq[idx] + Jq[idx] @ m            # adder tree
    addr  = clip((acc * beta_q) >> 4, -128, 127)
    tanh  = TANH_ROM[addr & 0xFF]
    return +1 if tanh + r8 > 0 else -1       # a tie gives -1
```

### `Config.__init__(name, float_math, rng, sequential, sweeps, beta_max, trace)`
Holds the sampler options. The defaults match the hardware (Q4.4 math, LFSR random numbers, 16 parallel updates, `beta_rom`). Each option can switch one simplification back to its ideal version.
```
store all arguments as attributes
```

---

## Self-checks

### `self_checks(A, B, scale, rng)`
Checks that the encoding is correct before running experiments. Returns the shared minimum energy of the valid squares.
```
build a random 3-clue problem
1. for 200 random states: E_ising(m) - f(x) must be the same constant  -> conversion is correct
2. for each batch: J within the batch must be all zero                -> parallel updates are safe
3. with no clues: all 576 squares have equal energy, and every
   single-spin flip from a valid square raises the energy             -> valid squares are strict minima
4. with clues: the lowest-energy squares are exactly completions(clues)
return E_min
```

### `print_hand_values(A, B, scale)`
Prints J and h for one sample spin, alongside the hand-derived expected values (h = -3A, J = -A/2 with 9 partners, and a clue spin with h = -3A + B/2).
```
prob = make_problem({(0,0): 0}, A, B, scale)
i = spin_of(0, 1, 2)
print h[i] vs expected, J values of its coupled partners, and each partner's (r,c,d)
print the clue spin's h vs expected
print whether Q4.4 is exact
```

---

## Experiments

### `parse_range(s)`
Parses `"a-b"` or `"a"` into a `(low, high)` pair.
```
a, _, b = s.partition("-")
return int(a), int(b or a)
```

### `run_experiment(puzzles, cfg, runs, A, B, scale, seed)`
Anneals each puzzle `runs` times and records the results.
```
for each puzzle p:
    prob = make_problem(clues, A, B, scale)
    for k in 0..runs-1:
        m, first = anneal(prob, clue spins, cfg, seed derived from (seed, p, k))
        record (clue count, is_solved(m), first)
return records
```

### `summarize(rows)`
Reduces the records to: % solved at the end, % ever solved during the anneal, and median first-solved sweep.
```
end  = 100 * mean(solved flags)
ever = 100 * (runs with a first-solved sweep) / total
med  = median(first-solved sweeps) or NaN
return end, ever, med
```

### `main()`
Command-line driver: parses the options, runs the self-checks, shows one worked example, optionally exports the `coupling_mem` image, prints an FPGA timing estimate, and runs the success-rate table (or an ablation comparison with `--ablate`).
```
parse args
print_hand_values; self_checks
generate puzzles
anneal puzzle 0 with trace; print the grid, broken rules, and energy at sample sweeps
if --export-mem: write "addr byte" lines for all J (4096) and h (64) values
print cycles per anneal and the fraction spent reloading J rows
configs = [as configured] or the ablation list
for each config: run_experiment -> summarize -> print a table row
if several clue counts were used: print the success rate per clue count
```

### `solve_shared_puzzles(max_runs=20)`
The default entry point. Anneals each puzzle in `puzzles.py` with the hardware model, retrying with new seeds up to `max_runs` times, and prints the result plus any row or column conflicts.
```
for each puzzle in PUZZLES:
    clues = nonzero cells (digits converted to 0-based)
    prob = make_problem(clues, A=1, B=4, scale=1)
    for run in 0..max_runs-1:
        m = anneal(prob, ..., Config("hardware"), seed=run)
        if is_solved(m): break
    print clue grid next to the result grid
    print SOLVED / not solved and the number of anneals
    print check_latin_square_conflicts(m_to_grid(m))
```

### `m_to_grid(m)`
Decodes spins to a 4x4 grid of digits 1–4. A cell holds 0 unless exactly one of its digits is active.
```
for each (r, c):
    ds = active digits at (r, c)
    grid[r][c] = ds[0] + 1 if exactly one else 0
return grid
```

### `check_latin_square_conflicts(grid)`
Lists every row and column that doesn't contain 1–4 exactly once.
```
for i in 0..3:
    if sorted(row i) != [1,2,3,4]: add "row i: ..."
    if sorted(col i) != [1,2,3,4]: add "col i: ..."
return conflicts
```
