import numpy as np

from puzzles import PUZZLES, N

ROW = N
COL = N

def find_empty(grid):

    best = None
    best_count = COL + 1
    for i in range(ROW):
        for j in range(COL):
            if (grid[i][j] == 0):
                used = set(grid[i, :]) | set(grid[:, j])
                count = COL - len(used - {0})
                if (count < best_count):
                    best = [i,j]
                    best_count = count
    return best

def dead_end(grid):

    for i in range(ROW):
        for d in range(1, COL+1):
            if (d not in grid[i, :]):
                if (not any(grid[i][j] == 0 and d not in grid[:, j] for j in range(COL))):
                    return True
            if (d not in grid[:, i]):
                if (not any(grid[j][i] == 0 and d not in grid[j, :] for j in range(ROW))):
                    return True
    return False

def check_conflicts(grid, location):
    for i in range(ROW):
        if (i != location[0]):
            if(grid[i][location[1]] == grid[location[0]][location[1]]):
                return 1
    for j in range(COL):
        if (j != location[1]):
            if(grid[location[0]][j] == grid[location[0]][location[1]]):
                return 1
    return 0

def solve_latin_square(grid):
    location = find_empty(grid)

    if (location is None):
        return True

    if (dead_end(grid)):
        return False

    for val in range(1, COL+1):
        grid[location[0]][location[1]] = val
        if (not check_conflicts(grid, location)):
            if (solve_latin_square(grid)):
                return True

    grid[location[0]][location[1]] = 0
    return False

for n, puzzle in enumerate(PUZZLES, 1):
    grid = np.array(puzzle)
    print(f"Puzzle {n} (0 = empty):")
    print(grid)
    if (solve_latin_square(grid)):
        print("Solution:")
        print(grid)
    else:
        print("no solution")
    print()
