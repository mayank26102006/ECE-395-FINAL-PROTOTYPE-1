import random
import runpy

N = 8
NUM_PUZZLES = 64
MIN_CLUES = 13
MAX_CLUES = 32
SEED = 1

rng = random.Random(SEED)

def random_row(square):

    row = []

    def fill(c):
        if c == N:
            return True
        options = [d for d in range(1, N + 1)
                   if d not in row and all(prev[c] != d for prev in square)]
        rng.shuffle(options)
        for d in options:
            row.append(d)
            if fill(c + 1):
                return True
            row.pop()
        return False

    fill(0)
    return row

def random_square():

    square = []
    for _ in range(N):
        square.append(random_row(square))
    return square

def random_puzzle():

    square = random_square()
    keep = set(rng.sample(range(N * N), rng.randint(MIN_CLUES, MAX_CLUES)))
    return [[square[r][c] if N * r + c in keep else 0 for c in range(N)] for r in range(N)]

PUZZLES = [random_puzzle() for _ in range(NUM_PUZZLES)]

if __name__ == "__main__":
    scripts = ["recursive_latin_square.py"] + (["latin_square.py"] if N == 4 else [])
    for script in scripts:
        print(f"===== {script} =====")
        runpy.run_path(script, run_name="__main__")
        print()
