"""sudoku_gui.py - 4x4 Sudoku solved by the p-bit Ising machine on the FPGA.

    python sudoku_gui.py

The PC makes a random puzzle and writes it into the STM32 through the ST-LINK.
The STM32 turns it into Ising couplings, loads them into the FPGA over SPI,
starts the anneal and reads the 64 spins back. The PC shows the answer.
Before running: flash.ps1 (firmware) and U8 holding the Ising bitstream.
"""
import queue
import random
import threading
import time
import tkinter as tk
from tkinter import ttk

from board import Board, BoardError, random_puzzle, solve_cpu, count_solutions

S0 = [[0, 1, 2, 3], [2, 3, 0, 1], [1, 0, 3, 2], [3, 2, 1, 0]]   # same as firmware

BG = "#f6f6f3"
INK = "#1d1d1b"
MUTED = "#6b6b66"
CLUE_BG = "#e4e4de"
FPGA = "#1f5fbf"
BAD = "#c0392b"
GOOD = "#1e8449"
CELL = 92          # pixels at 100 % display scaling; main() rescales it
F = 1.0            # display scale factor


def spin_on(spins, r, c, d):
    return (spins >> ((((d - S0[r][c]) & 3) << 4) | (r << 2) | c)) & 1


def bad_cells(grid, puzzle):
    bad = set()
    for r in range(4):
        for c in range(4):
            v = grid[r][c]
            if v not in (1, 2, 3, 4) or (puzzle[r][c] and puzzle[r][c] != v):
                bad.add((r, c))
                continue
            for r2 in range(4):
                for c2 in range(4):
                    if (r2, c2) != (r, c) and grid[r2][c2] == v and (
                            r2 == r or c2 == c or (r2 // 2, c2 // 2) == (r // 2, c // 2)):
                        bad.add((r, c))
    return bad


class App:
    def __init__(self, root):
        self.root = root
        root.title("FPGA Ising machine - 4x4 Sudoku")
        root.configure(bg=BG)
        self.q = queue.Queue()
        self.board = None
        self.busy = False
        self.auto = False
        self.rng = random.Random()
        self.puzzle = [[0] * 4 for _ in range(4)]
        self.shown = [[0] * 4 for _ in range(4)]
        self.bad = set()
        self.spins = None
        self.solves = 0
        self.first_try = 0

        style = ttk.Style()
        style.configure("TButton", font=("Segoe UI", 11), padding=6)

        tk.Label(root, text="4x4 Sudoku on a p-bit Ising machine (Lattice ECP5)", bg=BG, fg=INK,
                 font=("Segoe UI Semibold", 17)).grid(row=0, column=0, columnspan=2, pady=(14, 0), padx=16, sticky="w")
        tk.Label(root, text="PC  ->  ST-LINK  ->  STM32  ->  SPI  ->  FPGA: 64 p-bits, one per (row, column, digit)",
                 bg=BG, fg=MUTED, font=("Segoe UI", 10)).grid(row=1, column=0, columnspan=2, padx=16, sticky="w")

        # ---- puzzle grid ----
        side = CELL * 4 + 8
        self.cv = tk.Canvas(root, width=side, height=side, bg=BG, highlightthickness=0)
        self.cv.grid(row=2, column=0, padx=16, pady=12)
        self.cv.bind("<Button-1>", self.on_click)

        # ---- right panel ----
        right = tk.Frame(root, bg=BG)
        right.grid(row=2, column=1, sticky="n", padx=(0, 16), pady=12)
        tk.Label(right, text="The FPGA's 64 spins (on = that digit is in that cell)", bg=BG, fg=INK,
                 font=("Segoe UI Semibold", 10)).pack(anchor="w")
        self.sp = tk.Canvas(right, width=int((4 * 84 + 30) * F), height=int(110 * F), bg=BG, highlightthickness=0)
        self.sp.pack(anchor="w", pady=(4, 10))

        btns = tk.Frame(right, bg=BG)
        btns.pack(anchor="w", fill="x")
        self.b_new = ttk.Button(btns, text="New puzzle", command=self.new_puzzle)
        self.b_new.grid(row=0, column=0, padx=(0, 6), pady=3, sticky="we")
        self.b_solve = ttk.Button(btns, text="Solve on FPGA", command=self.solve)
        self.b_solve.grid(row=0, column=1, padx=6, pady=3, sticky="we")
        self.b_auto = ttk.Button(btns, text="Auto demo", command=self.toggle_auto)
        self.b_auto.grid(row=0, column=2, padx=6, pady=3, sticky="we")
        self.b_clear = ttk.Button(btns, text="Clear (type your own)", command=self.clear)
        self.b_clear.grid(row=1, column=0, columnspan=2, padx=(0, 6), pady=3, sticky="we")

        row = tk.Frame(right, bg=BG)
        row.pack(anchor="w", pady=(8, 0))
        tk.Label(row, text="Clues:", bg=BG, fg=INK, font=("Segoe UI", 10)).pack(side="left")
        self.clues = tk.IntVar(value=5)
        tk.Scale(row, from_=4, to=10, orient="horizontal", variable=self.clues, length=150, bg=BG,
                 highlightthickness=0, showvalue=True).pack(side="left", padx=6)
        tk.Label(row, text="(fewer = harder)", bg=BG, fg=MUTED, font=("Segoe UI", 9)).pack(side="left")

        self.status = tk.Label(right, text="", bg=BG, fg=INK, font=("Segoe UI Semibold", 13), justify="left")
        self.status.pack(anchor="w", pady=(12, 2))
        self.detail = tk.Label(right, text="", bg=BG, fg=MUTED, font=("Consolas", 10), justify="left")
        self.detail.pack(anchor="w")

        tk.Label(root, text="Click a blank cell to type a digit (cycles 1-4). Grey = clue, blue = found by the FPGA, "
                            "red = breaks a rule.", bg=BG, fg=MUTED, font=("Segoe UI", 9)
                 ).grid(row=3, column=0, columnspan=2, padx=16, pady=(0, 12), sticky="w")

        self.draw()
        self.set_status("Connecting to the board...", INK)
        self.run_bg(self.connect)
        self.root.after(50, self.poll)

    # ---------------- drawing ----------------
    def draw(self):
        cv = self.cv
        cv.delete("all")
        o = 4
        for r in range(4):
            for c in range(4):
                x, y = o + c * CELL, o + r * CELL
                clue = self.puzzle[r][c]
                bad = (r, c) in self.bad
                fill = CLUE_BG if clue else ("#f9e3e0" if bad else "white")
                cv.create_rectangle(x, y, x + CELL, y + CELL, fill=fill, outline="#b9b9b2")
                v = clue or self.shown[r][c]
                if v:
                    txt = "?" if v == 5 else str(v)
                    color = INK if clue else (BAD if bad else FPGA)
                    cv.create_text(x + CELL / 2, y + CELL / 2, text=txt, fill=color,
                                   font=("Segoe UI Semibold", 38))
        for k in range(3):
            w = 4 if k in (0, 2) else 2
            p = o + k * 2 * CELL
            cv.create_line(o, p, o + 4 * CELL, p, width=w, fill=INK)
            cv.create_line(p, o, p, o + 4 * CELL, width=w, fill=INK)
        cv.create_line(o, o + 2 * CELL, o + 4 * CELL, o + 2 * CELL, width=4, fill=INK)
        cv.create_line(o + 2 * CELL, o, o + 2 * CELL, o + 4 * CELL, width=4, fill=INK)
        cv.create_line(o + 4 * CELL, o, o + 4 * CELL, o + 4 * CELL, width=4, fill=INK)
        cv.create_line(o, o + 4 * CELL, o + 4 * CELL, o + 4 * CELL, width=4, fill=INK)
        self.draw_spins()

    def draw_spins(self):
        sp = self.sp
        sp.delete("all")
        s = int(18 * F)
        for d in range(4):
            x0 = d * int(84 * F) + 4
            sp.create_text(x0 + 2 * s, int(8 * F), text="digit %d" % (d + 1), fill=MUTED, font=("Segoe UI", 9))
            for r in range(4):
                for c in range(4):
                    if self.spins is not None:
                        lit = spin_on(self.spins, r, c, d)
                    else:
                        lit = self.shown[r][c] == d + 1 or self.puzzle[r][c] == d + 1
                    x, y = x0 + c * s, int(18 * F) + r * s
                    sp.create_rectangle(x, y, x + s - 2, y + s - 2, outline="#b9b9b2",
                                        fill=(FPGA if lit else "white"))

    def set_status(self, text, color=INK, detail=""):
        self.status.config(text=text, fg=color)
        self.detail.config(text=detail)

    # ---------------- actions ----------------
    def on_click(self, ev):
        if self.busy:
            return
        c, r = (ev.x - 4) // CELL, (ev.y - 4) // CELL
        if 0 <= r < 4 and 0 <= c < 4:
            self.puzzle[r][c] = (self.puzzle[r][c] + 1) % 5
            self.reset_answer()
            n = count_solutions([row[:] for row in self.puzzle])
            self.set_status({0: "No solution exists for these clues", 1: "Unique solution: press Solve"}.get(
                n, "Several solutions: the FPGA will find one"), BAD if n == 0 else INK)

    def reset_answer(self):
        self.shown = [[0] * 4 for _ in range(4)]
        self.bad = set()
        self.spins = None
        self.draw()

    def clear(self):
        if self.busy:
            return
        self.puzzle = [[0] * 4 for _ in range(4)]
        self.reset_answer()
        self.set_status("Click cells to enter your own puzzle", INK)

    def new_puzzle(self):
        if self.busy:
            return
        self.puzzle, _ = random_puzzle(self.rng, clues=self.clues.get())
        self.reset_answer()
        n = sum(v != 0 for row in self.puzzle for v in row)
        self.set_status("New puzzle: %d clues, %d blanks" % (n, 16 - n), INK)

    def solve(self):
        if self.busy or self.board is None:
            return
        self.reset_answer()
        self.busy = True
        self.set_status("Solving on the FPGA...", FPGA)
        p = [row[:] for row in self.puzzle]
        self.run_bg(lambda: ("result", p, self.board.solve(p, max_attempts=20)))

    def toggle_auto(self):
        self.auto = not self.auto
        self.b_auto.config(text="Stop auto" if self.auto else "Auto demo")
        if self.auto and not self.busy:
            self.auto_step()

    def auto_step(self):
        if not self.auto:
            return
        self.new_puzzle()
        self.root.after(1500, self.solve)

    # ---------------- background work ----------------
    def run_bg(self, fn):
        def work():
            try:
                self.q.put(fn())
            except BoardError as e:
                self.q.put(("error", str(e)))
            except Exception as e:                     # keep the GUI alive
                self.q.put(("error", "%s: %s" % (type(e).__name__, e)))
        threading.Thread(target=work, daemon=True).start()

    def connect(self):
        b = Board()
        st = b.status()
        return ("connected", b, st)

    def poll(self):
        try:
            while True:
                self.handle(self.q.get_nowait())
        except queue.Empty:
            pass
        self.root.after(50, self.poll)

    def handle(self, msg):
        kind = msg[0]
        if kind == "connected":
            self.board, st = msg[1], msg[2]
            if st["state"] == "ready":
                self.set_status("Board ready. Press New puzzle, then Solve on FPGA.", GOOD,
                                "FPGA booted from U8 in %d ms" % st["boot_done_ms"])
                self.new_puzzle()
            else:
                self.set_status("Board: %s (%s)" % (st["state"], st["fail"]), BAD,
                                "Reset the board or re-run flash.ps1")
        elif kind == "error":
            self.busy = False
            self.auto = False
            self.b_auto.config(text="Auto demo")
            self.set_status("Problem talking to the board", BAD, msg[1])
            if self.board is None:
                self.root.after(3000, lambda: self.run_bg(self.connect))
        elif kind == "result":
            self.replay(msg[1], msg[2], 0)

    def replay(self, puzzle, res, k):
        """Show every attempt the FPGA made, then the final answer."""
        hist = res["history"]
        if k < len(hist) - 1:
            grid, nbad = hist[k]
            self.shown, self.bad, self.spins = grid, bad_cells(grid, puzzle), None
            self.draw()
            self.set_status("Attempt %d: %d rule(s) broken, annealing again..." % (k + 1, nbad), BAD)
            self.root.after(450, lambda: self.replay(puzzle, res, k + 1))
            return
        self.shown = res["grid"]
        self.bad = bad_cells(self.shown, puzzle)
        self.spins = res["spins"]
        self.draw()
        self.busy = False
        cpu = solve_cpu(puzzle)
        agree = cpu is not None and cpu == res["grid"]
        e_ok = res["e_fpga"] == res["e_sw"]
        if res["solved"]:
            self.solves += 1
            self.first_try += res["attempts"] == 1
            self.set_status("Solved by the FPGA in %d attempt%s" % (res["attempts"], "" if res["attempts"] == 1 else "s"),
                            GOOD)
        else:
            self.set_status("Not solved in %d attempts (%d rules broken)" % (res["attempts"], res["conflicts"]), BAD)
        lines = [
            "FPGA anneal          %6.1f ms per attempt (200 sweeps)" % (res["anneal_us"] / 1000),
            "STM32 total          %6d ms (load clues + %d anneal%s)" % (res["total_ms"], res["attempts"],
                                                                         "" if res["attempts"] == 1 else "s"),
            "PC <-> board         %6.1f s  (ST-LINK debug link)" % res["pc_s"],
            "Ising energy         %6d   FPGA %s STM32 check" % (res["e_fpga"], "==" if e_ok else "!="),
            "PC solver agrees     %6s" % ("yes" if agree else ("no" if cpu else "no solution")),
            "Session              %d solved, %d first try" % (self.solves, self.first_try),
        ]
        self.detail.config(text="\n".join(lines))
        if self.auto:
            self.root.after(3500, self.auto_step)


def main():
    try:                                   # sharp text on scaled Windows displays
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except Exception:
        pass
    root = tk.Tk()
    global CELL, F
    F = max(1.0, float(root.tk.call('tk', 'scaling')) / (96 / 72))
    CELL = int(92 * F)
    root.resizable(False, False)
    App(root)
    root.mainloop()


if __name__ == "__main__":
    main()
