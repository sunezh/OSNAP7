#!/usr/bin/env python3
"""Compare the OSNAP7 ASAP7 models with the ASAP7 paper's device tables.

    python3 scripts/paper_check.py [--l 20n | --l none] [--keep]

Reference: L.T. Clark et al., "ASAP7: A 7-nm finFET predictive process design kit",
Microelectronics Journal 53 (2016), Tables 3 and 4: typical corner, 25 C, per fin,
VDD = 0.7 V.
  Idsat  |Id| at |Vgs| = |Vds| = 0.7 V
  Ieff   (Id(|Vgs|=0.7, |Vds|=0.35) + Id(|Vgs|=0.35, |Vds|=0.7)) / 2
  Ioff   |Id| at Vgs = 0, |Vds| = 0.7 V (NMOS: the sum of the source, gate and body currents,
         because rounding at the 0.7 V drain is up to 0.2 pA, too much for the SRAM device)
  Vtsat  |Vgs| where |Id| = 10 nA per fin, |Vds| = 0.7 V   (Vtlin: |Vds| = 0.05 V)
  SS     swing over the decade below that point: |Vgs|(10 nA) - |Vgs|(1 nA), |Vds| = 0.7 V
  DIBL   (Vtlin - Vtsat) / 0.65 V
The paper does not state its Vt criterion. Its own Ioff, SS and Vt values are consistent
with a constant-current threshold of about 10 nA per fin (RVT NMOS: 0.019 nA x
10^(170 mV / 63 mV/dec) = 9.5 nA), so that criterion is used here.

Needs ngspice 44 or newer and the models from `source env.sh` (or ASAP7_MODELS set).
--l none omits l, so the model card default (21 nm) applies; default is the PDK's 20n.
This is a report, not a pass/fail test: the paper rounds Vt to 10 mV and predates the
BSIM-CMG version the models now run on, so a few percent of difference is expected.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

OSNAP7 = Path(__file__).resolve().parent.parent
FLAVOURS = ("sram", "rvt", "lvt", "slvt")  # the paper's column order
VDD, VHALF, VLIN = 0.7, 0.35, 0.05
ICC = 10e-9  # constant-current threshold criterion, per fin

# Tables 3 (NMOS) and 4 (PMOS), columns SRAM RVT LVT SLVT.
PAPER = {
    "n": {"idsat": (28.57, 37.85, 45.19, 50.79), "ieff": (13.07, 18.13, 23.56, 28.67),
          "ioff": (0.001, 0.019, 0.242, 2.444), "vtsat": (0.25, 0.17, 0.10, 0.04),
          "vtlin": (0.27, 0.19, 0.12, 0.06), "ss": (62.44, 63.03, 62.90, 63.33),
          "dibl": (19.23, 21.31, 22.32, 22.55)},
    "p": {"idsat": (26.90, 32.88, 39.88, 45.60), "ieff": (11.37, 14.08, 18.18, 22.64),
          "ioff": (0.004, 0.023, 0.230, 2.410), "vtsat": (0.20, 0.16, 0.10, 0.04),
          "vtlin": (0.22, 0.19, 0.13, 0.07), "ss": (64.34, 64.48, 64.44, 64.94),
          "dibl": (24.10, 30.36, 31.06, 31.76)},
}
ROWS = (("idsat", "Idsat (uA)", "{:.2f}"), ("ieff", "Ieff (uA)", "{:.2f}"),
        ("ioff", "Ioff (nA)", "{:.3f}"), ("vtsat", "Vtsat (V)", "{:.3f}"),
        ("vtlin", "Vtlin (V)", "{:.3f}"), ("ss", "SS (mV/dec)", "{:.2f}"),
        ("dibl", "DIBL (mV/V)", "{:.2f}"))


def deck(models: str, lparam: str) -> str:
    lines = [f"* OSNAP7 paper check ({lparam or 'card default l'})",
             f'.lib "{models}/asap7.lib" tt', ".temp 25",
             f"vg g 0 {VDD}", f"vdd vdd 0 {VDD}",
             # PMOS gate follows VDD - vg, so the one sweep sets |Vgs| for both types
             "egp gp 0 vdd g 1"]
    sweep = []
    for f in FLAVOURS:
        for t in ("n", "p"):
            for cond, vds in (("sat", VDD), ("half", VHALF), ("lin", VLIN)):
                dev, src = f"n{t}_{f}_{cond}", f"v{t}_{f}_{cond}"
                if t == "n":
                    lines += [f"{src} d{t}_{f}_{cond} 0 {vds}",
                              f"{dev} d{t}_{f}_{cond} g 0 0 {t}mos_{f} {lparam} nfin=1"]
                else:
                    lines += [f"{src} d{t}_{f}_{cond} 0 {VDD - vds}",
                              f"{dev} d{t}_{f}_{cond} gp vdd vdd {t}mos_{f} {lparam} nfin=1"]
            sweep += [f"let id_{t}_{f} = abs(i(v{t}_{f}_sat))",
                      f"let ih_{t}_{f} = abs(i(v{t}_{f}_half))",
                      f"let ilin_{t}_{f} = abs(i(v{t}_{f}_lin))",
                      f"meas dc idsat_{t}_{f} find id_{t}_{f} at={VDD}",
                      f"meas dc il_{t}_{f} find id_{t}_{f} at={VHALF}",
                      f"meas dc ih_{t}_{f} find ih_{t}_{f} at={VDD}",
                      f"meas dc vtsat_{t}_{f} when id_{t}_{f}={ICC} rise=1",
                      f"meas dc vtlin_{t}_{f} when ilin_{t}_{f}={ICC} rise=1",
                      f"meas dc v1n_{t}_{f} when id_{t}_{f}={ICC / 10} rise=1"]
    # the sweep starts below 0 so the decade under Vt exists even for SLVT
    return "\n".join(lines + [".control", f"dc vg -0.3 {VDD} 0.001"] + sweep
                     + [".endc", ".end", ""])


def ioff_deck(models: str, lparam: str) -> str:
    """Off-currents, each read from terminals at 0 V, where the drain's 0.7 V adds no rounding."""
    lines = [f"* OSNAP7 paper check: Ioff ({lparam or 'card default l'})",
             f'.lib "{models}/asap7.lib" tt', ".temp 25", f"vdd vdd 0 {VDD}"]
    prints = []
    for f in FLAVOURS:
        lines += [f"v{x}_{f} {x}n_{f} 0 0" for x in "sgb"]
        lines += [f"nn_{f} vdd gn_{f} sn_{f} bn_{f} nmos_{f} {lparam} nfin=1",
                  f"vd_{f} dp_{f} 0 0", f"np_{f} dp_{f} vdd vdd vdd pmos_{f} {lparam} nfin=1"]
        prints += [f"let ioff_n_{f} = abs(i(vs_{f}) + i(vg_{f}) + i(vb_{f}))",
                   f"let ioff_p_{f} = abs(i(vd_{f}))", f"print ioff_n_{f} ioff_p_{f}"]
    return "\n".join(lines + [".control", "op"] + prints + [".endc", ".end", ""])


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--l", default="20n", help="gate length to pass, or 'none' (default 20n)")
    ap.add_argument("--keep", action="store_true", help="keep the generated decks and log")
    a = ap.parse_args()
    models = os.environ.get("ASAP7_MODELS", str(OSNAP7 / "pdk/asap7/libs.tech/ngspice"))
    ngspice = os.environ.get("NGSPICE", "ngspice")
    if not Path(models, "asap7.lib").exists():
        sys.exit(f"no models at {models}: run `source {OSNAP7}/env.sh` first")
    lparam = "" if a.l == "none" else f"l={a.l}"

    work = Path(tempfile.mkdtemp(prefix="osnap7_paper_"))
    log = ""
    for name, text in (("check.sp", deck(models, lparam)), ("ioff.sp", ioff_deck(models, lparam))):
        (work / name).write_text(text)
        log += subprocess.run([ngspice, "-b", str(work / name)], capture_output=True,
                              text=True).stdout
    (work / "check.log").write_text(log)
    val = {m.group(1): float(m.group(2)) for m in
           re.finditer(r"^(\w+)\s*=\s*([-+0-9.eE]+)", log, re.M)}

    print(f"ASAP7 models vs paper Tables 3/4 (TT, 25 C, per fin), "
          f"{'l=' + a.l if lparam else 'card default l (21 nm)'}; "
          f"cells: OSNAP7 / paper / difference")
    missing = False
    for t, name in (("n", "NMOS"), ("p", "PMOS")):
        print(f"\n{name:<13}" + "".join(f"{f.upper():>26}" for f in FLAVOURS))
        for key, label, fmt in ROWS:
            cells = []
            for i, f in enumerate(FLAVOURS):
                try:
                    if key == "ieff":
                        v = (val[f"ih_{t}_{f}"] + val[f"il_{t}_{f}"]) / 2 * 1e6
                    elif key == "dibl":
                        v = (val[f"vtlin_{t}_{f}"] - val[f"vtsat_{t}_{f}"]) / (VDD - VLIN) * 1e3
                    elif key in ("vtsat", "vtlin"):
                        v = val[f"{key}_{t}_{f}"]
                    elif key == "ss":
                        v = (val[f"vtsat_{t}_{f}"] - val[f"v1n_{t}_{f}"]) * 1e3
                    else:
                        v = val[f"{key}_{t}_{f}"] * (1e6 if key == "idsat" else 1e9)
                except KeyError:
                    cells.append(f"{'missing':>26}")
                    missing = True
                    continue
                ref = PAPER[t][key][i]
                diff = (f"{(v - ref) * 1e3:+.0f}mV" if key in ("vtsat", "vtlin")
                        else f"{(v / ref - 1) * 100:+.1f}%")
                cells.append(f"{fmt.format(v)} / {fmt.format(ref)} / {diff}".rjust(26))
            print(f"{label:<13}" + "".join(cells))
    if a.keep or missing:
        print(f"\ndecks and log kept in {work}")
    else:
        shutil.rmtree(work)
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
