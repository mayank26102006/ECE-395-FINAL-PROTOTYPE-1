import itertools
import numpy as np

def energy(m, J, h):

    return -0.5 * m @ J @ m - h @ m

def local_field(m, J, h, i):

    return J[i] @ m + h[i]

def delta_E_flip(m, J, h, i):

    return 2.0 * m[i] * local_field(m, J, h, i)

def to_q44(x):

    return np.clip(np.round(np.asarray(x) * 16), -128, 127).astype(np.int64)

def energy_raw(m, Jq, hq):

    m = np.asarray(m, dtype=np.int64)
    return int(-(m @ Jq @ m + 2 * (hq @ m)))

def brute_force(J, h):
    n = len(h)
    states = np.array(list(itertools.product([-1, 1], repeat=n)), dtype=float)
    E = -0.5 * np.einsum("ki,ij,kj->k", states, J, states) - states @ h
    k = int(np.argmin(E))
    return states[k], E[k]

def metropolis_sweep(m, J, h, beta, rng):
    n = len(m)
    for i in rng.integers(0, n, size=n):
        dE = delta_E_flip(m, J, h, i)
        if dE <= 0 or rng.random() < np.exp(-beta * dE):
            m[i] = -m[i]

if __name__ == "__main__":
    rng = np.random.default_rng(1)

    J2 = np.array([[0, 1], [1, 0.]])
    assert energy(np.array([1., 1.]), J2, np.zeros(2)) == -1.0
    assert energy(np.array([1., -1.]), J2, np.zeros(2)) == +1.0

    J3 = np.array([[0, 1, 0], [1, 0, -1], [0, -1, 0.]])
    h3 = np.zeros(3)
    expected = {
        (1, 1, 1): 0.0, (1, 1, -1): -2.0, (1, -1, 1): 0.0, (1, -1, -1): 2.0,
        (-1, 1, 1): 2.0, (-1, 1, -1): 0.0, (-1, -1, 1): -2.0, (-1, -1, -1): 0.0,
    }
    for state, E_expected in expected.items():
        m = np.array(state, dtype=float)
        assert energy(m, J3, h3) == E_expected, (state, energy(m, J3, h3), E_expected)
    print("checkpoint 1 ok: hand-computed energies (2-kid + 3-kid table)")

    n = 8
    A = rng.normal(size=(n, n)); J = np.triu(A, 1); J = J + J.T
    h = rng.normal(size=n)
    for _ in range(200):
        m = rng.choice([-1., 1.], size=n); i = rng.integers(n)
        m2 = m.copy(); m2[i] *= -1
        assert np.isclose(delta_E_flip(m, J, h, i), energy(m2, J, h) - energy(m, J, h))
    print("checkpoint 2 ok: delta_E matches full recompute")

    best_m, best_E = brute_force(J3, h3)
    assert best_E == -2.0
    assert tuple(best_m) in [(1., 1., -1.), (-1., -1., 1.)]
    print("checkpoint 3 ok: brute force matches the 3-kid optimum (E=-2)")

    n, beta = 4, 0.7
    A = rng.normal(size=(n, n)); J4 = np.triu(A, 1); J4 = J4 + J4.T
    h4 = rng.normal(size=n) * 0.5
    states = np.array(list(itertools.product([-1., 1.], repeat=n)))
    E = np.array([energy(s, J4, h4) for s in states])
    P = np.exp(-beta * E); P /= P.sum()

    m = rng.choice([-1., 1.], size=n)
    counts = np.zeros(len(states))
    idx = {tuple(s): k for k, s in enumerate(states)}
    for s in range(60000):
        metropolis_sweep(m, J4, h4, beta, rng)
        if s >= 20:
            counts[idx[tuple(m)]] += 1
    emp = counts / counts.sum()
    max_diff = np.abs(emp - P).max()
    assert max_diff < 0.01
    print(f"checkpoint 4 ok: Metropolis matches Boltzmann (max diff = {max_diff:.4f})")

    for state, E_expected in expected.items():
        assert energy_raw(state, to_q44(J3), to_q44(h3)) == 32 * E_expected
    n = 64
    A = rng.normal(size=(n, n)) * 2; Jq = to_q44(np.triu(A, 1)); Jq = Jq + Jq.T
    hq = to_q44(rng.normal(size=n))
    for _ in range(100):
        m = rng.choice([-1, 1], size=n)
        assert np.isclose(energy_raw(m, Jq, hq) / 32, energy(m.astype(float), Jq / 16, hq / 16))
    print(f"checkpoint 5 ok: energy_raw matches 32*energy (last sample: {energy_raw(m, Jq, hq)})")

    print("ALL CHECKPOINTS PASSED")
