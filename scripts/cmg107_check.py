#!/usr/bin/env python3
"""Run the ASAP7 cards on BSIM-CMG 107 and 111 and compare both with the ASAP7 paper (MOD-1).

    XYCE="$(nix-build nix/xyce.nix --no-out-link --max-jobs 0)/bin/Xyce" \\
        python3 scripts/cmg107_check.py [--l 20n] [--keep]

The ASAP7 cards were made for BSIM-CMG 107; OSNAP7 runs them on 111. Columns:
  107      the original HSPICE cards on Xyce's built-in BSIM-CMG 107.0.0
  111      OSNAP7's models: the converted cards on BSIM-CMG 111.0.0 in ngspice
  111+fin  the same, with 107's description of the fin. 107 uses the fin thickness (6.5 nm);
           since 110 the model uses 2 x area / perimeter, 5.9 nm for this fin. GEOMOD = 4
           takes the area as a parameter, and THETASCE, THETASW and THETADIBL replace what
           111 derives from its own short-channel scaling length. This shows how much of the
           difference between 107 and 111 comes from the fin description alone.
  paper    Tables 3 and 4; scripts/paper_check.py has the values and defines the quantities
Ioff here is the source current of the NMOS, which leaves out gate-induced drain leakage
(GIDL), and the drain current of the PMOS, where GIDL is negligible. The second table splits
the NMOS off-current by terminal: source = channel, gate = tunnelling, body = GIDL.

Two checks come first, and the script exits with 1 if one fails:
  simulators  Xyce's BSIM-CMG 111 (111.2.1) gives the same off-currents, terminal by terminal,
              as ngspice's 111.0.0. It lacks the cards' XL (+1 nm of gate length), so l makes
              up for it.
  GIDL        the body current of the SRAM NMOS equals the model equation worked out here.

Needs Xyce 7.10, ngspice 44 or newer, and the models from `source env.sh` or models/build.py
(or ASAP7_MODELS set). Environment: XYCE, NGSPICE. Takes a few seconds.
"""
import argparse
import csv
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

OSNAP7 = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(OSNAP7 / "scripts"), str(OSNAP7 / "models")]
import build  # noqa: E402  (models/build.py: the pinned ASAP7 cards)
from paper_check import FLAVOURS, ICC, PAPER, ROWS, VDD, VHALF, VLIN  # noqa: E402

EPS0 = 8.8542e-12  # F/m, as in BSIM-CMG
XL = 1e-9  # the cards' XL, which Xyce's BSIM-CMG 111 does not have
IGNORED = {107: set(), 111: {"CAPMOD", "COREMOD", "NSEG", "ETAQM", "XL"}}  # by Xyce, per level
TIMEOUT = 60  # seconds per simulation; each normally takes under one


def fail(message: str) -> None:
    sys.exit(f"cmg107_check.py: {message}")


def metres(text: str) -> float:
    m = re.fullmatch(r"([0-9.]+)n", text)
    return float(m.group(1)) * 1e-9 if m else float(text)


def card_params(card: str) -> dict:
    """The parameters of every model in an ASAP7 HSPICE card, by lower-case name."""
    models = {}
    for line in card.splitlines():
        m = re.match(r"\.model\s+(\S+)", line, re.IGNORECASE)
        if m:
            current = models.setdefault(m.group(1), {})
        elif line.startswith("+"):
            current.update({k.lower(): float(v) for k, v in re.findall(r"(\w+)\s*=\s*(\S+)", line)})
    return models


def xyce_card(card: str, level: int) -> str:
    """The original card for Xyce's MOSFET level 107 or 111, instead of HSPICE's 72."""
    card, models = re.subn(r"(?m)^(\.model\s+\S+\s+[np]mos\s+)level\s*=\s*72\s*$",
                           rf"\g<1>level={level}", card)
    card, versions = re.subn(r"(?m)^\+version\s*=\s*107\b", "+", card)
    if (models, versions) != (8, 8):
        fail(f"expected 8 level-72, version-107 models in the ASAP7 card, found {models}, {versions}")
    return card


def scl_107(p: dict) -> float:
    """BSIM-CMG 107's short-channel scaling length, for the triple gate (GEOMOD = 1)."""
    ratio = p["epsrsub"] / 3.9
    scl = math.sqrt(0.5 * ratio * p["tfin"] * p["eot"] * (1 + p["tfin"] / (4 * ratio * p["eot"])))
    heff = math.sqrt(p["hfin"] * (p["hfin"] + 2 * ratio * p["eot"]) / 8)
    return 1 / math.sqrt(1 / scl**2 + 0.25 / heff**2)


def with_fin_107(card: str, params: dict, l: float) -> str:
    """OSNAP7's converted card, with 111's fin geometry parameters set to 107's fin."""
    def add(m):
        p = params[m.group(1)]
        width = 2 * p["hfin"] + p["tfin"]
        x = (l + p["xl"] - 2 * p["lint"]) / scl_107(p)
        new = {"geomod": 4, "w_ufcm": width, "ach_ufcm": width * p["tfin"] / 2,
               "cins_ufcm": width * p["epsrox"] * EPS0 / p["eot"]}
        new.update({k: 0.5 / (math.cosh(p[c] * x + 1e-6) - 1)
                    for k, c in (("thetasce", "dvt1"), ("thetasw", "dvt1"), ("thetadibl", "dsub"))})
        return m.group(0) + "\n+ " + " ".join(f"{k}={v:.12g}" for k, v in new.items())
    card, removed = re.subn(r"\bgeomod=1 ", "", card)
    card, models = re.subn(r"(?m)^\.model (\S+) bsimcmg type=-?1$", add, card)
    if (removed, models) != (8, 8):
        fail(f"expected 8 models with geomod=1 in the converted card, found {models}, {removed}")
    return card


def gidl_by_hand(p: dict) -> float:
    """BSIM-CMG's GIDL current per fin at Vgs = 0, Vds = VDD, 25 C (same in 107 and 111)."""
    field = (VDD - p["egidl"] + p["phig"] - p["easub"]) / (p["epsrsub"] / 3.9 * p["eot"])
    cubic = VDD**3 / (0.5 + VDD**3)  # CGIDL = 0.5 and PGIDL = 1 are defaults
    return p["agidl"] * (2 * p["hfin"] + p["tfin"]) * field * math.exp(-p["bgidl"] / field) * cubic


def circuit(kind: str, prefix: str, l: str) -> tuple:
    """Netlist lines shared by both simulators, the sweep, its node, and the currents to print."""
    lines, probes = [], []
    if kind == "off":  # every probe sits at 0 V, where the 0.7 V drain adds no rounding
        for f in FLAVOURS:
            lines += [f"v{x}_{f} {x}n_{f} 0 0" for x in "sgb"] + [f"vp_{f} dp_{f} 0 0"]
            lines += [f"{prefix}n_{f} vdd gn_{f} sn_{f} bn_{f} nmos_{f} l={l} nfin=1",
                      f"{prefix}p_{f} dp_{f} vdd vdd vdd pmos_{f} l={l} nfin=1"]
            probes += [f"v{x}_{f}" for x in "sgbp"]
        return ["vdd vdd 0 0"] + lines, f"dc vdd {VDD} {VDD} 0.1", "vdd", probes
    for f in FLAVOURS:
        for cond, vds in (("sat", VDD), ("half", VHALF), ("lin", VLIN)):
            for t in "np":
                src = f"v{t}_{f}_{cond}"
                drain, rest = (vds, "g 0 0") if t == "n" else (VDD - vds, "gp vdd vdd")
                lines += [f"{src} {t}_{f}_{cond} 0 {drain}",
                          f"{prefix}{t}_{f}_{cond} {t}_{f}_{cond} {rest} {t}mos_{f} l={l} nfin=1"]
                probes.append(src)
    # The PMOS gate follows VDD - vg, so one sweep sets |Vgs| for both types.
    return ([f"vdd vdd 0 {VDD}", "vg g 0 0", "egp gp 0 vdd g 1"] + lines,
            f"dc vg -0.3 {VDD} 0.001", "g", probes)


def run(command: list, work: Path, env: dict = None) -> str:
    try:
        r = subprocess.run(command, cwd=work, env=env, capture_output=True, text=True, timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        fail(f"no result after {TIMEOUT} s: {' '.join(command)} (in {work})")
    (work / f"{command[-1]}.log").write_text(r.stdout + r.stderr)
    return r.stdout + r.stderr


def table(rows: list, probes: list, log: str, name: str) -> dict:
    """{"x": sweep values, probe: |current| values} from rows of numbers."""
    if not rows or any(len(r) != len(probes) + 1 for r in rows):
        fail(f"{name} gave no usable results:\n{log[-1500:]}")
    columns = list(zip(*rows))
    return {"x": columns[0], **{p: [abs(v) for v in c] for p, c in zip(probes, columns[1:])}}


def xyce(work: Path, card: str, level: int, kind: str, l: str) -> dict:
    lines, dc, node, probes = circuit(kind, "m", l)
    name = f"xyce{level}_{kind}.cir"
    currents = " ".join(f"i({p})" for p in probes)
    # gmin: at its default 1e-12 S, BSIM-CMG 111.2.1 adds 0.7 pA between drain and body
    (work / name).write_text("\n".join(
        [f"* {name}", xyce_card(card, level), ".options device temp=25 gmin=1e-18"] + lines
        + [f".{dc}", f".print dc format=csv precision=10 v({node}) {currents}", ".end", ""]))
    log = run([os.environ.get("XYCE", "Xyce"), name], work)
    ignored = set(re.findall(r"No model parameter (\w+)", log))
    if ignored != IGNORED[level]:
        fail(f"Xyce level {level} ignored the card parameters {sorted(ignored)}, "
             f"expected {sorted(IGNORED[level])}")
    out = work / f"{name}.csv"
    rows = list(csv.reader(out.open()))[1:] if out.exists() else []
    return table([[float(v) for v in r] for r in rows], probes, log, name)


def ngspice(work: Path, label: str, loader: str, kind: str, l: str) -> dict:
    lines, dc, _, probes = circuit(kind, "n", l)
    name = f"ngspice{label}_{kind}.sp"
    (work / name).write_text("\n".join(
        [f"* {name}", loader, ".temp 25"] + lines
        + [".control", "set numdgt=10", "set wr_singlescale", dc,
           f"wrdata {name}.txt " + " ".join(f"i({p})" for p in probes), ".endc", ".end", ""]))
    # One OpenMP thread, as in verify.sh: several runs with 8 threads each stall one another.
    log = run([os.environ.get("NGSPICE", "ngspice"), "-b", name], work,
              dict(os.environ, SPICE_USERINIT_DIR=str(work)))
    out = work / f"{name}.txt"
    rows = [[float(v) for v in r.split()] for r in out.read_text().splitlines()] if out.exists() else []
    return table(rows, probes, log, name)


def quantities(sweep: dict, off: dict) -> dict:
    """The paper's quantities, keyed (type, quantity, flavour), in the paper's units."""
    x, result = sweep["x"], {}

    def at(probe, v):
        return sweep[probe][min(range(len(x)), key=lambda i: abs(x[i] - v))]

    def gate_voltage(probe, target):  # where the current last rises through target
        y = sweep[probe]
        i = max(i for i in range(len(y) - 1) if y[i] < target <= y[i + 1])
        return x[i] + (x[i + 1] - x[i]) * math.log(target / y[i]) / math.log(y[i + 1] / y[i])

    for t in "np":
        for f in FLAVOURS:
            sat, half, lin = (f"v{t}_{f}_{c}" for c in ("sat", "half", "lin"))
            vtsat, vtlin = gate_voltage(sat, ICC), gate_voltage(lin, ICC)
            for key, value in {
                    "idsat": at(sat, VDD) * 1e6,
                    "ieff": (at(half, VDD) + at(sat, VHALF)) / 2 * 1e6,
                    "ioff": off[f"vs_{f}" if t == "n" else f"vp_{f}"][0] * 1e9,
                    "vtsat": vtsat, "vtlin": vtlin,
                    "ss": (vtsat - gate_voltage(sat, ICC / 10)) * 1e3,
                    "dibl": (vtlin - vtsat) / (VDD - VLIN) * 1e3}.items():
                result[t, key, f] = value
    return result


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--l", default="20n", help="gate length (default 20n, as in ASAP7's own cells)")
    ap.add_argument("--keep", action="store_true", help="keep the decks and logs")
    a = ap.parse_args()
    models = Path(os.environ.get("ASAP7_MODELS", OSNAP7 / "pdk/asap7/libs.tech/ngspice")).absolute()
    if not (models / "asap7.lib").exists():
        fail(f"no models at {models}: run `source {OSNAP7}/env.sh` first")
    for variable, default in (("XYCE", "Xyce"), ("NGSPICE", "ngspice")):
        if not shutil.which(os.environ.get(variable, default)):
            fail(f"{default} not found: put it on PATH or set {variable} (Xyce: see nix/xyce.nix)")

    pins = json.loads((OSNAP7 / "models/sources.json").read_text())
    card = (build.fetch_files(pins, "asap7") / "models/hspice/7nm_TT_160803.pm").read_text()
    params, l = card_params(card), metres(a.l)
    work = Path(tempfile.mkdtemp(prefix="osnap7_cmg107_"))
    (work / ".spiceinit").write_text("set num_threads=1\n")
    shipped = f'.lib "{models}/asap7.lib" tt'
    fin = (f".control\npre_osdi {models}/bsimcmg.osdi\n.endc\n"
           + with_fin_107((models / "cards/7nm_TT.pm").read_text(), params, l))
    jobs = {("107", k): (xyce, work, card, 107, k, a.l) for k in ("off", "sweep")}
    jobs.update({("111", k): (ngspice, work, "111", shipped, k, a.l) for k in ("off", "sweep")})
    jobs.update({("111+fin", k): (ngspice, work, "111fin", fin, k, a.l) for k in ("off", "sweep")})
    jobs["control", "off"] = (xyce, work, card, 111, "off", f"{l + XL:.6g}")
    with ThreadPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        futures = {k: pool.submit(*job) for k, job in jobs.items()}
        data = {k: future.result() for k, future in futures.items()}
    columns = ("107", "111", "111+fin")
    q = {c: quantities(data[c, "sweep"], data[c, "off"]) for c in columns}

    print(f"ASAP7 cards on BSIM-CMG 107 and 111 (TT, 25 C, per fin, l={a.l})\n\nChecks")
    worst = max(abs(data["control", "off"][p][0] / data["111", "off"][p][0] - 1)
                for p in circuit("off", "n", a.l)[3])
    hand = gidl_by_hand(params["nmos_sram"])
    gidl = [data[c, "off"]["vb_sram"][0] for c in ("107", "111")]
    checks = [(worst < 0.001, f"simulators: all BSIM-CMG 111 off-currents in Xyce and ngspice agree "
                              f"within {worst * 100:.3f}%"),
              (all(abs(g / hand - 1) < 0.01 for g in gidl),
               f"GIDL, SRAM NMOS: {gidl[0] * 1e12:.3f} pA in 107, {gidl[1] * 1e12:.3f} pA in 111, "
               f"{hand * 1e12:.3f} pA by hand")]
    for good, text in checks:
        print(f"  {'PASS' if good else 'FAIL'}  {text}")

    exact = dict.fromkeys(columns, 0)
    for t, name in (("n", "NMOS"), ("p", "PMOS")):
        print(f"\n{name}: " + " / ".join(columns) + " / paper")
        print(" " * 13 + "".join(f"{f.upper():>34}" for f in FLAVOURS))
        for key, label, _ in ROWS:
            digits = {"ioff": 3}.get(key, 2)  # as printed in the paper
            cells = []
            for i, f in enumerate(FLAVOURS):
                ref = f"{PAPER[t][key][i]:.{digits}f}"
                for c in columns:
                    exact[c] += f"{q[c][t, key, f]:.{digits}f}" == ref
                shown = 3 if key in ("vtsat", "vtlin") else digits
                cells.append(" / ".join([f"{q[c][t, key, f]:.{shown}f}" for c in columns] + [ref]))
            print(f"{label:<13}" + "".join(f"{c:>34}" for c in cells))
    total = sum(len(FLAVOURS) for _ in "np" for _ in ROWS)
    print("\nValues equal to the paper's at its printed precision: "
          + ", ".join(f"{c}: {exact[c]} of {total}" for c in columns))

    print("\nNMOS off-current by terminal (pA)\n" + " " * 13
          + "".join(f"{h:>12}" for h in ("source", "gate", "body (GIDL)", "drain (sum)", "paper")))
    for i, f in enumerate(FLAVOURS):
        for c in columns[:2]:
            s, g, b = (data[c, "off"][f"v{x}_{f}"][0] * 1e12 for x in "sgb")
            print(f"{f.upper():<6}{c:<7}" + "".join(f"{v:>12.2f}" for v in (s, g, b, s + g + b))
                  + f"{PAPER['n']['ioff'][i] * 1e3:>12.0f}")
    if a.keep:
        print(f"\ndecks and logs kept in {work}")
    else:
        shutil.rmtree(work)
    return 0 if all(good for good, _ in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
