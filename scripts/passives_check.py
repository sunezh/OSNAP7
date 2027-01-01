#!/usr/bin/env python3
"""Check the resistor and capacitor estimates (models/passives.py) against published numbers.

    python3 scripts/passives_check.py

Prints three tables:
  1. Resistivity: the size formula against the published value of each metal layer.
  2. Resistance per um at minimum width, against OpenROAD-flow-scripts' two ASAP7 files.
  3. Capacitance between neighbouring fingers: the field solution behind the constant GAP,
     and the result per um against OpenROAD's extraction rules.
Sources, method and what the differences mean: Research/passives.md.

This is a report, not a pass/fail test. It needs no simulator; scripts/verify.sh checks what
ngspice makes of the models. The two OpenROAD files are downloaded once into build/downloads.
"""
import math
import re
import sys
from pathlib import Path

OSNAP7 = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(OSNAP7 / "models"))
import build  # noqa: E402  (its checksum-verified download)
from passives import EPS0, GAP, ILD_RATIO, K, LAYERS, RHO_BULK, RHO_SIZE  # noqa: E402

# Published ASAP7 resistivity in ohm nm: arXiv 2106.08402, Table V.
RHO_PUBLISHED = {1: 43.2, 2: 43.2, 3: 43.2, 4: 36.9, 5: 36.9, 6: 32.0, 7: 32.0, 8: 28.8, 9: 28.8}

# OpenROAD-flow-scripts, flow/platforms/asap7/: commit and SHA-256 of each file.
ORFS = "https://raw.githubusercontent.com/The-OpenROAD-Project/OpenROAD-flow-scripts"
ORFS_FILES = {
    "setRC.tcl": ("09df6d28c6af8aa479bf4784930484a1b5fb4196",
                  "ce6e29fe23b648839009c53035901066653d5850f9419ba85169c715b2cebd14"),
    "rcx_patterns.rules": ("212c7863c3d53f70d26ed1d7169f9dee997a4cd4",
                           "32a117e5e866d3de1406e8f18d65b6f1857781f156638941a4769e25ef5252cc"),
}


def openroad(name: str) -> str:
    rev, digest = ORFS_FILES[name]
    return build.fetch(f"{ORFS}/{rev}/flow/platforms/asap7/{name}", digest,
                       build.DOWNLOADS / "orfs" / rev / name).read_text()


def flux(n: int, odd: bool) -> float:
    """Charge on a quarter of a finger at 1 V, in units of the permittivity.

    The cross-section, in units of the minimum width: fingers 1 wide, 2 thick and 1 apart, with
    grounded planes 2 above and below (the neighbouring layers). By symmetry a quarter is
    enough: x from the finger's centre to the middle of the gap, y from its mid-height to the
    plane. The neighbouring fingers are at -1 V (odd) or +1 V (even). n grid cells per unit;
    solved by successive over-relaxation.
    """
    thick = LAYERS[1][1] / LAYERS[1][0]
    nx, fx, fy = n, n // 2, round(n * thick / 2)
    ny = fy + round(n * thick * ILD_RATIO)
    v = [[float(i <= fx and j <= fy) for i in range(nx + 1)] for j in range(ny + 1)]
    omega = 2 / (1 + math.sin(math.pi / (2 * ny)))
    change = 1.0
    while change > 1e-7:
        change = 0.0
        for j in range(ny):
            row, above, below = v[j], v[j + 1], v[j - 1 if j else 1]
            for i in range(0 if j > fy else fx + 1, nx if odd else nx + 1):
                left, right = row[i - 1 if i else 1], row[i + 1 if i < nx else i - 1]
                step = omega * ((left + right + above[i] + below[i]) / 4 - row[i])
                row[i] += step
                change = max(change, abs(step))
    to_plane = sum(v[ny - 1][i] * (0.5 if i in (0, nx) else 1) for i in range(nx + 1))
    to_gap = sum(v[j][nx - 1] * (1 if j else 0.5) for j in range(ny)) if odd else 0.0
    return to_plane + to_gap


def field_solution() -> list:
    """(cells per unit, coupling factor) for three grids, then the extrapolated factor."""
    grids = [(n, flux(n, True) - flux(n, False)) for n in (10, 20, 40)]
    # At a conductor's corner the error of a capacitance falls as (grid spacing)^(4/3).
    p, (coarse, fine) = 2 ** (4 / 3), (grids[-2][1], grids[-1][1])
    return grids + [(None, (p * fine - coarse) / (p - 1))]


def coupling_table(rules: str, layer: int) -> dict:
    """OpenRCX coupling (pF/um, per side) by spacing in nm, with both adjacent layers present."""
    head = f"Metal {layer} OVER {layer - 1} UNDER {layer + 1}\n"
    if head not in rules:
        sys.exit(f"passives_check.py: no '{head.strip()}' table in rcx_patterns.rules")
    rows = rules.split(head, 1)[1].split("\n", 1)[1].split("END", 1)[0].split("\n")
    return {round(float(r.split()[0]) * 1e3): float(r.split()[1]) for r in rows if r.strip()}


def main() -> None:
    set_rc = dict((int(m), float(r) * 1e3) for m, r in
                  re.findall(r"-layer M(\d) -resistance (\S+)", openroad("setRC.tcl")))
    rules = openroad("rcx_patterns.rules")
    # RESOVER is the whole wire's resistance; the coupling tables repeat half of it per side.
    rcx = {m: 1e3 * float(re.search(rf"^Metal {m} RESOVER 0\nDIST .*\n\S+ \S+ \S+ (\S+)",
                                    rules, re.M).group(1)) for m in LAYERS}

    print("1. Resistivity at minimum width, ohm nm")
    print(f"   formula: {RHO_BULK} + {RHO_SIZE:g} * (1/w + 1/t), w and t in nm\n")
    print("   Layer    w    t   formula  published   difference")
    rho = {m: RHO_BULK + RHO_SIZE * (1 / w + 1 / t) for m, (w, t) in LAYERS.items()}
    for m, (w, t) in LAYERS.items():
        print(f"   M{m}    {w:4d} {t:4d} {rho[m]:9.2f} {RHO_PUBLISHED[m]:10.1f} "
              f"{(rho[m] / RHO_PUBLISHED[m] - 1) * 100:+11.1f}%")

    print("\n2. Resistance at minimum width, ohm/um (in brackets: OpenROAD / OSNAP7)\n")
    print("   Layer   OSNAP7   ohm/sq   OpenROAD setRC.tcl   OpenROAD rcx_patterns.rules")
    for m, (w, t) in LAYERS.items():
        r = rho[m] / (w * t) * 1e3
        print(f"   M{m}    {r:8.1f} {rho[m] / t:8.2f} {set_rc[m]:13.1f} ({set_rc[m] / r:.2f})"
              f" {rcx[m]:19.1f} ({rcx[m] / r:.2f})")

    print("\n3. Capacitance between neighbouring fingers at minimum width and spacing\n")
    for n, factor in field_solution():
        label = f"field solution, {n} cells per width" if n else "extrapolated to a fine grid"
        print(f"   {label:<36} {factor:.3f} * k * eps0")
    c = GAP * K * EPS0 * 1e9
    print(f"   {'models/passives.py':<36} {GAP:.3f} * k * eps0 = {c:.4f} fF/um with k = {K}\n")
    print("   Layer   OSNAP7   OpenROAD   OpenROAD / OSNAP7   k that would match OpenROAD")
    for m in range(2, 10):
        table, s, note = coupling_table(rules, m), LAYERS[m][0], ""
        if s in table:
            value = table[s] * 1e3
        else:  # M6 and M7 list 24 and 48 nm, not their 32 nm: interpolate as a power law
            lo, hi = max(x for x in table if x < s), min(x for x in table if x > s)
            power = math.log(table[hi] / table[lo]) / math.log(hi / lo)
            value = table[lo] * (s / lo) ** power * 1e3
            note = f"   (interpolated between {lo} and {hi} nm)"
        print(f"   M{m}    {c:8.4f} {value:10.4f} {value / c:15.2f} {K * value / c:22.1f}{note}")


if __name__ == "__main__":
    main()
