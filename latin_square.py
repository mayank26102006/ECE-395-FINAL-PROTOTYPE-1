import argparse
import itertools
import re
import sys
from pathlib import Path

import numpy as np

from ising import energy, energy_raw, to_q44

HERE = Path(__file__).resolve().parent
N = 4
NUM_SPINS = N * N * N
NUM_PBITS = 16
NUM_BATCHES = NUM_SPINS // NUM_PBITS
H_BASE = NUM_SPINS * NUM_SPINS

LOAD_CYCLES = NUM_PBITS * (NUM_SPINS + 1)
CYCLES_PER_BATCH = LOAD_CYCLES + 10

def _read(name):
    return (HERE / name).read_text(encoding="utf-8")

def load_tanh_rom():

    rom = np.zeros(256, dtype=np.int64)
    for idx, val in re.findall(r"rom\[(\d+)\]\s*=\s*8'h([0-9a-fA-F]+)", _read("tanh_lut.sv")):
        v = int(val, 16)
        rom[int(idx)] = v - 256 if v >= 128 else v
    return rom

def load_beta_rom():

    pairs = re.findall(r"beta_rom\[(\d+)\]\s*=\s*8'h([0-9a-fA-F]+)", _read("anneal_ctrl.sv"))
    rom = np.zeros(len(pairs), dtype=np.int64)
    for idx, val in pairs:
        rom[int(idx)] = int(val, 16)
    return rom

def load_lfsr_seeds():

    block = re.search(r"LFSR_SEEDS[^=]*=\s*'\{(.*?)\}", _read("ising_top.sv"), re.S).group(1)
    return [int(s, 16) for s in re.findall(r"16'h([0-9a-fA-F]{4})", block)]

def lfsr_sequence(seed=0xACE1):

    seq = np.zeros(65535, dtype=np.int64)
    s = seed
    for t in range(65535):
        seq[t] = s
        s = (s >> 1) ^ (0xCA44 if s & 1 else 0)
    assert s == seed, "lfsr.sv recurrence is not maximal length"
    return seq

TANH_ROM = load_tanh_rom()
BETA_ROM = load_beta_rom()
LFSR_SEEDS = load_lfsr_seeds()
LFSR_SEQ = lfsr_sequence()
_POS = {int(s): t for t, s in enumerate(LFSR_SEQ)}
LFSR_PHASE = np.array([_POS[s] for s in LFSR_SEEDS[:NUM_PBITS]])

L0 = [[(r + c) % N for c in range(N)] for r in range(N)]

def spin_of(r, c, d):

    return ((d - L0[r][c]) % N) * NUM_PBITS + N * r + c

def rcd_of(i):
    k, cell = divmod(i, NUM_PBITS)
    r, c = divmod(cell, N)
    return r, c, (L0[r][c] + k) % N

def build_groups():
    groups = []
    for r, c in itertools.product(range(N), repeat=2):
        groups.append([spin_of(r, c, d) for d in range(N)])
    for r, d in itertools.product(range(N), repeat=2):
        groups.append([spin_of(r, c, d) for c in range(N)])
    for c, d in itertools.product(range(N), repeat=2):
        groups.append([spin_of(r, c, d) for r in range(N)])
    return groups

GROUPS = build_groups()
G_MAT = np.zeros((len(GROUPS), NUM_SPINS), dtype=np.int64)
for g, members in enumerate(GROUPS):
    G_MAT[g, members] = 1

def build_qubo(clues, A=1.0, B=4.0):

    Q = np.zeros((NUM_SPINS, NUM_SPINS))
    const = 0.0
    for members in GROUPS:
        for i in members:
            Q[i, i] -= A
            for j in members:
                if i != j:
                    Q[i, j] += A
        const += A
    for (r, c), d in clues.items():
        Q[spin_of(r, c, d), spin_of(r, c, d)] -= B
    return Q, const

def qubo_to_ising(Q):

    h = -0.5 * Q.sum(axis=1)
    J = -0.5 * Q
    np.fill_diagonal(J, 0.0)
    return J, h

def make_problem(clues, A, B, scale):
    Q, const = build_qubo(clues, A, B)
    J, h = qubo_to_ising(Q * scale)
    Jq, hq = to_q44(J), to_q44(h)
    exact = np.array_equal(Jq, J * 16) and np.array_equal(hq, h * 16)
    return dict(Q=Q * scale, const=const * scale, J=J, h=h, Jq=Jq, hq=hq, exact=exact)

def all_latin_squares():
    rows = list(itertools.permutations(range(N)))
    squares = []

    def extend(sq):
        if len(sq) == N:
            squares.append(tuple(sq))
            return
        for row in rows:
            if all(row[c] != prev[c] for prev in sq for c in range(N)):
                extend(sq + [row])

    extend([])
    return squares

SQUARES = all_latin_squares()
assert len(SQUARES) == 576

def square_to_m(sq):
    m = -np.ones(NUM_SPINS, dtype=np.int64)
    for r, c in itertools.product(range(N), repeat=2):
        m[spin_of(r, c, sq[r][c])] = 1
    return m

def completions(clues):
    return [sq for sq in SQUARES if all(sq[r][c] == d for (r, c), d in clues.items())]

def random_puzzle(rng, n_clues, unique=False):
    for _ in range(10000):
        sq = SQUARES[rng.integers(len(SQUARES))]
        cells = rng.permutation(N * N)[:n_clues]
        clues = {(int(k) // N, int(k) % N): sq[k // N][k % N] for k in cells}
        if not unique or len(completions(clues)) == 1:
            return clues, sq
    raise RuntimeError(f"no unique puzzle found with {n_clues} clues")

def is_solved(m, clue_spins):
    x = (m > 0).astype(np.int64)
    return bool(np.all(G_MAT @ x == 1) and np.all(x[clue_spins] == 1))

def grid_lines(m, clues):
    lines = []
    x = m > 0
    for r in range(N):
        cells = []
        for c in range(N):
            ds = [d for d in range(N) if x[spin_of(r, c, d)]]
            s = str(ds[0] + 1) if len(ds) == 1 else ("." if not ds else "*")
            cells.append(f"[{s}]" if (r, c) in clues else f" {s} ")
        lines.append("".join(cells))
    return lines

def clue_lines(clues):
    return ["".join(f"[{clues[(r, c)] + 1}]" if (r, c) in clues else " . " for c in range(N))
            for r in range(N)]

def broken_rules(m):
    x = (m > 0).astype(np.int64)
    sums = G_MAT @ x
    names = []
    for g, s in enumerate(sums):
        if s != 1:
            kind, rest = divmod(g, N * N)
            a, b = divmod(rest, N)
            label = [f"cell ({a + 1},{b + 1})", f"row {a + 1} digit {b + 1}", f"col {a + 1} digit {b + 1}"][kind]
            names.append(f"{label}: {s} set")
    return names

def beta_schedule(sweeps, beta_max):

    if sweeps is None and beta_max is None:
        return BETA_ROM, BETA_ROM / 16.0
    n = sweeps or len(BETA_ROM)
    lin = np.linspace(0.05, beta_max or 3.0, n)
    return np.clip(np.round(lin * 16), 0, 255).astype(np.int64), lin

def anneal(prob, clue_spins, cfg, run_seed):

    rng = np.random.default_rng(run_seed)
    t0 = int(rng.integers(65535))
    beta_q, beta_f = beta_schedule(cfg.sweeps, cfg.beta_max)
    Jq, hq, J, h = prob["Jq"], prob["hq"], prob["J"], prob["h"]
    m = -np.ones(NUM_SPINS, dtype=np.int64)
    draw = 0

    def rand8(pbits):
        nonlocal draw
        if cfg.rng == "lfsr":
            t = (LFSR_PHASE[pbits] + t0 + draw * CYCLES_PER_BATCH) % 65535
            v = LFSR_SEQ[t] & 0xFF
            out = np.where(v >= 128, v - 256, v)
        else:
            out = rng.integers(-128, 128, size=len(pbits))
        draw += 1
        return out

    def update(idx, sweep):
        pbits = idx % NUM_PBITS
        r8 = rand8(pbits)
        if cfg.float_math:
            local = h[idx] + J[idx] @ m
            r = r8 / 128.0 if cfg.rng == "lfsr" else rng.uniform(-1, 1, size=len(idx))
            return np.where(np.tanh(beta_f[sweep] * local) + r > 0, 1, -1)
        acc = hq[idx] + Jq[idx] @ m
        scaled = (acc * beta_q[sweep]) >> 4
        addr = np.clip(scaled, -128, 127)
        tanh = TANH_ROM[addr & 0xFF]
        return np.where(tanh + r8 > 0, 1, -1)

    first, trace = None, []
    for sweep in range(len(beta_q)):
        if cfg.sequential:
            for i in range(NUM_SPINS):
                m[i] = update(np.array([i]), sweep)[0]
        else:
            for b in range(NUM_BATCHES):
                idx = np.arange(b * NUM_PBITS, (b + 1) * NUM_PBITS)
                m[idx] = update(idx, sweep)
        if first is None and is_solved(m, clue_spins):
            first = sweep + 1
        if cfg.trace:
            trace.append(energy_raw(m, Jq, hq) / 32 if not cfg.float_math else energy(m, J, h))
    return m, first, trace

class Config:
    def __init__(self, name, float_math=False, rng="lfsr", sequential=False,
                 sweeps=None, beta_max=None, trace=False):
        self.name, self.float_math, self.rng, self.sequential = name, float_math, rng, sequential
        self.sweeps, self.beta_max, self.trace = sweeps, beta_max, trace

def self_checks(A, B, scale, rng):
    clues, _ = random_puzzle(rng, 3)
    prob = make_problem(clues, A, B, scale)
    Q, const, J, h = prob["Q"], prob["const"], prob["J"], prob["h"]

    offsets = []
    for _ in range(200):
        m = rng.choice([-1, 1], size=NUM_SPINS)
        x = (m + 1) / 2
        offsets.append(energy(m.astype(float), J, h) - (x @ Q @ x + const))
    assert np.allclose(offsets, offsets[0]), "QUBO -> Ising conversion is wrong"

    for b in range(NUM_BATCHES):
        sl = slice(b * NUM_PBITS, (b + 1) * NUM_PBITS)
        assert not np.any(J[sl, sl]), f"batch {b} has internal couplings"

    free = make_problem({}, A, B, scale)
    Es = []
    for sq in SQUARES:
        m = square_to_m(sq)
        E0 = energy_raw(m, free["Jq"], free["hq"])
        Es.append(E0)
        local = free["hq"] + free["Jq"] @ m
        dE = 2 * 32 * m * local / 16
        assert np.all(dE > 0), "a valid square is not a strict local minimum"
    assert len(set(Es)) == 1, "valid squares do not share one energy"

    Ec = {sq: energy_raw(square_to_m(sq), prob["Jq"], prob["hq"]) for sq in SQUARES}
    best = min(Ec.values())
    assert {sq for sq, e in Ec.items() if e == best} == set(completions(clues)), \
        "clue-consistent squares are not the energy minimum"
    return Es[0] / 32

def print_hand_values(A, B, scale):
    prob = make_problem({(0, 0): 0}, A, B, scale)
    i = spin_of(0, 1, 2)
    partners = np.nonzero(prob["J"][i])[0]
    print(f"Hand values for x[row 1, col 2, digit 3] (spin {i}):")
    print(f"  h = {prob['h'][i]:+.4g}  (Q4.4 {prob['hq'][i]:+d})   expected -3*A*scale = {-3 * A * scale:+.4g}")
    print(f"  {len(partners)} coupled partners, J = "
          f"{sorted(set(prob['J'][i][partners].tolist()))}  (Q4.4 {sorted(set(prob['Jq'][i][partners].tolist()))})")
    for j in partners:
        r, c, d = rcd_of(j)
        print(f"    spin {j:2d} = x[row {r + 1}, col {c + 1}, digit {d + 1}]")
    k = spin_of(0, 0, 0)
    print(f"  clue variable x[row 1, col 1, digit 1]: h = {prob['h'][k]:+.4g}  "
          f"expected (-3*A + B/2)*scale = {(-3 * A + B / 2) * scale:+.4g}")
    print(f"  Q4.4 exact: {prob['exact']}")

def parse_range(s):
    a, _, b = s.partition("-")
    return int(a), int(b or a)

def run_experiment(puzzles, cfg, runs, A, B, scale, seed):
    rows = []
    for p, (clues, _) in enumerate(puzzles):
        prob = make_problem(clues, A, B, scale)
        cs = np.array([spin_of(r, c, d) for (r, c), d in clues.items()], dtype=np.int64)
        for k in range(runs):
            m, first, _ = anneal(prob, cs, cfg, run_seed=seed * 1_000_003 + p * 1009 + k)
            rows.append((len(clues), is_solved(m, cs), first))
    return rows

def summarize(rows):
    ok = [r[1] for r in rows]
    firsts = [r[2] for r in rows if r[2] is not None]
    return (100 * np.mean(ok), 100 * len(firsts) / len(rows),
            np.median(firsts) if firsts else float("nan"))

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--clues", default="4", help="clue count, or range a-b (random per puzzle)")
    ap.add_argument("--puzzles", type=int, default=1)
    ap.add_argument("--runs", type=int, default=10, help="anneals per puzzle")
    ap.add_argument("--unique", action="store_true", help="only puzzles with exactly one solution")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--A", type=float, default=1.0, help="rule penalty")
    ap.add_argument("--clue-strength", dest="B", type=float, default=4.0)
    ap.add_argument("--scale", type=float, default=1.0)
    ap.add_argument("--float", dest="float_math", action="store_true", help="float math instead of Q4.4 + tanh ROM")
    ap.add_argument("--rng", choices=["lfsr", "numpy"], default="lfsr")
    ap.add_argument("--sequential", action="store_true", help="update one spin at a time")
    ap.add_argument("--sweeps", type=int, help="replace the beta_rom ramp with linspace(0.05, beta-max, N)")
    ap.add_argument("--beta-max", type=float)
    ap.add_argument("--ablate", action="store_true", help="compare each simplification switched off on its own")
    ap.add_argument("--fclk", type=float, default=25.0, help="FPGA clock in MHz, for the time estimate")
    ap.add_argument("--export-mem", help="write the first puzzle's coupling_mem image here")
    args = ap.parse_args()

    rng = np.random.default_rng(args.seed)
    print_hand_values(args.A, args.B, args.scale)
    e_min = self_checks(args.A, args.B, args.scale, rng)
    print(f"\nSelf-checks passed: conversion, batch independence, all 576 squares at E_min = {e_min:g}"
          f" (no clues), single flips cost energy, clue-consistent squares are the minimum.\n")

    lo, hi = parse_range(args.clues)
    puzzles = [random_puzzle(rng, int(rng.integers(lo, hi + 1)), args.unique) for _ in range(args.puzzles)]

    base = Config("as configured", args.float_math, args.rng, args.sequential, args.sweeps, args.beta_max)
    n_sweeps = len(beta_schedule(args.sweeps, args.beta_max)[0])

    clues, hidden = puzzles[0]
    prob = make_problem(clues, args.A, args.B, args.scale)
    if not prob["exact"]:
        print("WARNING: J/h are not exactly representable in Q4.4 at this A/B/scale; hardware values are rounded.")
    cs = np.array([spin_of(r, c, d) for (r, c), d in clues.items()], dtype=np.int64)
    ex_cfg = Config("example", base.float_math, base.rng, base.sequential, base.sweeps, base.beta_max, trace=True)
    m, first, trace = anneal(prob, cs, ex_cfg, run_seed=args.seed)
    print(f"Example puzzle ({len(clues)} clues, {len(completions(clues))} valid completions):")
    for a, b in zip(clue_lines(clues), grid_lines(m, clues)):
        print(f"  {a}     {b}")
    bad = broken_rules(m)
    print(f"  -> {'SOLVED' if is_solved(m, cs) else 'not solved'}"
          f"{f' (first solved at sweep {first})' if first else ''}")
    for b in bad[:8]:
        print(f"     broken: {b}")
    if trace:
        marks = [0, len(trace) // 4, len(trace) // 2, 3 * len(trace) // 4, len(trace) - 1]
        print("  energy by sweep: " + ", ".join(f"{s + 1}: {trace[s]:g}" for s in marks)
              + f"   (solved energy = {energy_raw(square_to_m(hidden), prob['Jq'], prob['hq']) / 32:g})")

    if args.export_mem:
        with open(args.export_mem, "w") as f:
            for a in range(H_BASE + NUM_SPINS):
                v = prob["Jq"][a // NUM_SPINS, a % NUM_SPINS] if a < H_BASE else prob["hq"][a - H_BASE]
                f.write(f"{a} {int(v) & 0xFF:02x}\n")
        print(f"  wrote coupling_mem image ({H_BASE + NUM_SPINS} bytes) to {args.export_mem}")

    cycles = n_sweeps * NUM_BATCHES * CYCLES_PER_BATCH
    load = n_sweeps * NUM_BATCHES * LOAD_CYCLES
    print(f"\nFPGA time per anneal: {n_sweeps} sweeps x {NUM_BATCHES} batches x {CYCLES_PER_BATCH} cycles"
          f" = {cycles:,} cycles = {cycles / args.fclk / 1e3:.1f} ms at {args.fclk:g} MHz"
          f" ({100 * load / cycles:.1f}% spent reloading J rows)")

    configs = [base]
    if args.ablate:
        configs = [
            Config("hardware (Q4.4, LFSR, 16 parallel, beta_rom)"),
            Config("  + float math", float_math=True),
            Config("  + numpy RNG", rng="numpy"),
            Config("  + sequential updates", sequential=True),
            Config("  + 1000-sweep ramp", sweeps=1000, beta_max=3.0),
            Config("  + steeper ramp (beta_max 6)", sweeps=200, beta_max=6.0),
            Config("ideal (float, numpy, sequential)", float_math=True, rng="numpy", sequential=True),
        ]

    print(f"\n{args.puzzles} puzzle(s) x {args.runs} runs, clues {args.clues}, A={args.A:g}, B={args.B:g}, scale={args.scale:g}")
    print(f"{'configuration':48s} {'solved at end':>14s} {'ever solved':>12s} {'median sweep':>13s}")
    results = {}
    for cfg in configs:
        rows = run_experiment(puzzles, cfg, args.runs, args.A, args.B, args.scale, args.seed)
        results[cfg.name] = rows
        end, ever, med = summarize(rows)
        print(f"{cfg.name:48s} {end:13.0f}% {ever:11.0f}% {med:13.0f}")

    rows = results[configs[0].name]
    counts = sorted({r[0] for r in rows})
    if len(counts) > 1:
        print(f"\nBy number of clues ({configs[0].name}):")
        for k in counts:
            sub = [r for r in rows if r[0] == k]
            print(f"  {k} clues: {100 * np.mean([r[1] for r in sub]):3.0f}% solved  ({len(sub)} runs)")

def solve_shared_puzzles(max_runs=20):

    from puzzles import PUZZLES
    for puzzle in PUZZLES:
        clues = {(r, c): v - 1 for r in range(N) for c in range(N) if (v := puzzle[r][c])}
        prob = make_problem(clues, A=1.0, B=4.0, scale=1.0)
        cs = np.array([spin_of(r, c, d) for (r, c), d in clues.items()], dtype=np.int64)
        for run in range(max_runs):
            m, _, _ = anneal(prob, cs, Config("hardware"), run_seed=run)
            if is_solved(m, cs):
                break
        for a, b in zip(clue_lines(clues), grid_lines(m, clues)):
            print(f"  {a}     {b}")
        print(f"  -> {'SOLVED' if is_solved(m, cs) else 'not solved'} after {run + 1} anneal(s)")
        conflicts = check_latin_square_conflicts(m_to_grid(m))
        print(f"  -> row/col conflicts: {', '.join(conflicts) if conflicts else 'none'}\n")

def m_to_grid(m):

    x = m > 0
    grid = np.zeros((N, N), dtype=int)
    for r, c in itertools.product(range(N), repeat=2):
        ds = [d for d in range(N) if x[spin_of(r, c, d)]]
        grid[r][c] = ds[0] + 1 if len(ds) == 1 else 0
    return grid

def check_latin_square_conflicts(grid):

    conflicts = []
    for i in range(N):
        if sorted(grid[i, :]) != list(range(1, N + 1)):
            conflicts.append(f"row {i + 1}: {grid[i, :].tolist()}")
        if sorted(grid[:, i]) != list(range(1, N + 1)):
            conflicts.append(f"col {i + 1}: {grid[:, i].tolist()}")
    return conflicts

if __name__ == "__main__":
    if len(sys.argv) > 1:
        main()
    else:
        solve_shared_puzzles()
