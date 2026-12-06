"""board.py - PC side of the Sudoku demo: talks to the STM32 mailbox `sdk`
through the ST-LINK (STM32_Programmer_CLI in HOTPLUG mode, so the running
firmware is not reset), and generates random 4x4 Sudoku puzzles.

Mailbox layout: see the header of Src/main.c.
"""
import glob
import os
import random
import re
import subprocess
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ELF = os.path.join(HERE, "Debug", "sudoku_demo.elf")
GCC_BIN = (r"C:\ST\STM32CubeIDE_2.2.0\STM32CubeIDE\plugins"
           r"\com.st.stm32cube.ide.mcu.externaltools.gnu-tools-for-stm32.14.3.rel1.win32_1.0.100.202602081740"
           r"\tools\bin")
NO_WINDOW = 0x08000000 if os.name == "nt" else 0       # no console flash on Windows

MAGIC = 0x554B4453
STATES = {0: "booting FPGA", 1: "ready", 2: "busy", 3: "error"}
FAILS = {0: "none", 1: "NO_POWER_GOOD", 2: "INITN_STUCK", 3: "CONFIG_ERROR",
         4: "DONE_TIMEOUT", 5: "STATUS_NOT_IDLE", 6: "ANNEAL_TIMEOUT"}
N_WORDS = 28 + 32 * 3


class BoardError(Exception):
    pass


def _find_cli():
    hits = glob.glob(r"C:\ST\**\STM32_Programmer_CLI.exe", recursive=True)
    if not hits:
        raise BoardError("STM32_Programmer_CLI.exe not found under C:\\ST")
    return hits[0]


def _s32(v):
    return v - (1 << 32) if v & 0x80000000 else v


def unpack_grid(lo, hi):
    v = (hi << 32) | lo
    return [[(v >> (4 * (4 * r + c))) & 0xF for c in range(4)] for r in range(4)]


def pack_grid(g):
    v = 0
    for r in range(4):
        for c in range(4):
            v |= (g[r][c] & 0xF) << (4 * (4 * r + c))
    return v & 0xFFFFFFFF, v >> 32


class Board:
    def __init__(self):
        self.cli = _find_cli()
        if not os.path.exists(ELF):
            raise BoardError("Debug/sudoku_demo.elf missing: run flash.ps1 first")
        out = subprocess.run([os.path.join(GCC_BIN, "arm-none-eabi-nm.exe"), ELF],
                             capture_output=True, text=True, creationflags=NO_WINDOW).stdout
        m = re.search(r"^([0-9a-fA-F]{8}) \w sdk$", out, re.M)
        if not m:
            raise BoardError("symbol sdk not found in the ELF")
        self.addr = int(m.group(1), 16)

    def _run(self, args):
        p = subprocess.run([self.cli, "-c", "port=SWD", "mode=HOTPLUG"] + args,
                           capture_output=True, text=True, creationflags=NO_WINDOW)
        out = p.stdout + p.stderr
        if p.returncode != 0 or "Error:" in out:
            v = re.search(r"Voltage\s*:\s*([\d.]+)", out)
            hint = ""
            if v and float(v.group(1)) < 1.0:
                hint = " (target voltage 0 V: is the board powered?)"
            elif v:
                hint = " (check the ST-LINK wires: SWDIO, SWCLK, NRST)"
            raise BoardError("ST-LINK failed" + hint)
        return out

    def read(self, nwords=N_WORDS):
        out = self._run(["-r32", hex(self.addr), str(4 * nwords)])
        words = []
        for line in out.splitlines():
            m = re.match(r"\s*0x[0-9A-Fa-f]{8}\s*:\s*(.*)$", line)
            if m:
                words += [int(w, 16) for w in m.group(1).split()]
        if len(words) < nwords:
            raise BoardError("short read from the STM32")
        return words[:nwords]

    def status(self):
        w = self.read(28)
        if w[0] != MAGIC:
            raise BoardError("mailbox magic missing: is sudoku_demo flashed?")
        return {"state": STATES.get(w[1], str(w[1])), "fail": FAILS.get(w[2], str(w[2])),
                "boot_done_ms": w[21], "solves": w[22], "runs": w[23]}

    def solve(self, puzzle, scale=0, max_attempts=0, timeout=30.0):
        """puzzle: 4x4 list, 0 = blank. Returns a result dict."""
        w = self.read(28)
        if w[0] != MAGIC:
            raise BoardError("mailbox magic missing: is sudoku_demo flashed?")
        if w[1] == 3:
            raise BoardError("board error: " + FAILS.get(w[2], str(w[2])))
        if w[1] == 0:
            raise BoardError("FPGA still booting, try again in a second")
        seq = (w[7] + 1) & 0xFFFFFFFF
        lo, hi = pack_grid(puzzle)
        params = (scale & 0xFF) | ((max_attempts & 0xFF) << 8)
        t0 = time.time()
        self._run(["-w32", hex(self.addr + 16)] + ["0x%08X" % x for x in (lo, hi, params, seq)])
        while True:
            time.sleep(0.15)
            w = self.read()
            if w[3] == seq and w[1] == 1:
                break
            if w[1] == 3:
                raise BoardError("board error: " + FAILS.get(w[2], str(w[2])))
            if time.time() - t0 > timeout:
                raise BoardError("timeout waiting for the STM32")
        n = w[8]
        hist = [(unpack_grid(w[28 + 3 * k], w[29 + 3 * k]), w[30 + 3 * k]) for k in range(n)]
        return {
            "attempts": n, "solved": bool(w[9]), "conflicts": w[10], "total_ms": w[11],
            "anneal_us": w[12], "load_us": w[13], "e_fpga": _s32(w[14]), "e_sw": _s32(w[15]),
            "energy_ok": w[16], "grid": unpack_grid(w[17], w[18]),
            "spins": (w[20] << 32) | w[19], "scale": w[24], "runs": w[23],
            "history": hist, "pc_s": time.time() - t0,
        }


# ---------------- puzzles ----------------
def _ok(g, r, c, v):
    for k in range(4):
        if g[r][k] == v or g[k][c] == v:
            return False
    br, bc = r // 2 * 2, c // 2 * 2
    return all(g[br + i][bc + j] != v for i in range(2) for j in range(2))


def count_solutions(g, limit=2):
    for r in range(4):
        for c in range(4):
            if g[r][c] == 0:
                n = 0
                for v in range(1, 5):
                    if _ok(g, r, c, v):
                        g[r][c] = v
                        n += count_solutions(g, limit - n)
                        g[r][c] = 0
                        if n >= limit:
                            return n
                return n
    return 1


def solve_cpu(g):
    g = [row[:] for row in g]

    def bt():
        for r in range(4):
            for c in range(4):
                if g[r][c] == 0:
                    for v in range(1, 5):
                        if _ok(g, r, c, v):
                            g[r][c] = v
                            if bt():
                                return True
                            g[r][c] = 0
                    return False
        return True
    return g if bt() else None


def random_solution(rng):
    g = [[0] * 4 for _ in range(4)]

    def bt(i):
        if i == 16:
            return True
        r, c = divmod(i, 4)
        for v in rng.sample(range(1, 5), 4):
            if _ok(g, r, c, v):
                g[r][c] = v
                if bt(i + 1):
                    return True
                g[r][c] = 0
        return False
    bt(0)
    return g


def random_puzzle(rng=None, clues=6):
    """Random puzzle with a unique solution and (at least) `clues` givens."""
    rng = rng or random.Random()
    sol = random_solution(rng)
    p = [row[:] for row in sol]
    cells = [(r, c) for r in range(4) for c in range(4)]
    rng.shuffle(cells)
    for r, c in cells:
        if sum(v != 0 for row in p for v in row) <= clues:
            break
        keep = p[r][c]
        p[r][c] = 0
        if count_solutions([row[:] for row in p]) != 1:
            p[r][c] = keep
    return p, sol


def valid_solution(g, puzzle):
    for r in range(4):
        for c in range(4):
            v = g[r][c]
            if not 1 <= v <= 4:
                return False
            if puzzle[r][c] and puzzle[r][c] != v:
                return False
            g[r][c] = 0
            good = _ok(g, r, c, v)
            g[r][c] = v
            if not good:
                return False
    return True
