#!/usr/bin/env python3
"""OSNAP7: prepare the ASAP7 BSIM-CMG sources for OpenVAF and ngspice.

    python3 asap7_models.py va   <BSIM-CMG source dir> <output dir>
    python3 asap7_models.py card <ASAP7 HSPICE card>   <output card>

va    Copies BSIM-CMG 111.0.0 (UC Berkeley, ECL-2.0) and turns it into a 4-terminal
      device named `bsimcmg`. Upstream the module is `bsimcmg_va(d, g, s, e, t)`, with an
      optional fifth, thermal terminal t. Here t leaves the port list and stays declared
      (`thermal t;`), so it becomes an internal node and every instance has the usual
      d g s e. Self-heating still works through the device's own Rth/Cth. The
      `$port_connected(t)` warning, which no longer applies, is removed.

card  Rewrites an ASAP7 HSPICE card (BSIM-CMG 107, `level = 72`) for that device:
      `.model <name> nmos|pmos level = 72` becomes `.model <name> bsimcmg type=1|-1`,
      and the parameters BSIM-CMG 111 no longer declares (level, version, capmod,
      coremod, nseg) are dropped. Everything else is copied unchanged.

Every edit checks that the upstream text it expects is present, so a change upstream
stops the build instead of producing a wrong model. Run by nix/models.nix.
"""
import re
import shutil
import sys
from pathlib import Path

VA_NOTICE = """\
// Modified for OSNAP7: module renamed bsimcmg_va -> bsimcmg and the optional thermal
// terminal t made an internal node, so the device has the 4 terminals d g s e of a
// SPICE MOSFET; the $port_connected(t) warning in bsimcmg_body.include is removed.
// No other change. The ECL-2.0 notice above applies to this modified file.
"""
PORTS_OLD = "module bsimcmg_va(d, g, s, e, t);\n    inout d, g, s, e, t;\n"
PORTS_NEW = VA_NOTICE + "module bsimcmg(d, g, s, e);\n    inout d, g, s, e;\n"
PORT_WARNING = """\
    if ($port_connected(t) == 1) begin
        if ((SHMOD == 0 || RTH0 == 0.0) && SH_WARN == 1) begin
            $strobe("The optional 5th terminal is present in instance %m but not active because SHMOD = 0 or RTH0 = 0.0");
        end
    end
"""
DROPPED = {"level", "version", "capmod", "coremod", "nseg"}


def replace_once(text: str, old: str, new: str, where: str) -> str:
    if text.count(old) != 1:
        sys.exit(f"asap7_models.py: expected text not found exactly once in {where}; "
                 "the upstream source changed")
    return text.replace(old, new)


def patch_va(src: Path, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for f in sorted(src.glob("bsimcmg*")) + [src / "LICENSE.txt", src / "NOTICE.txt"]:
        shutil.copyfile(f, out / f.name)
    va = out / "bsimcmg.va"
    va.write_text(replace_once(va.read_text(), PORTS_OLD, PORTS_NEW, va.name))
    body = out / "bsimcmg_body.include"
    body.write_text(replace_once(body.read_text(), PORT_WARNING, "", body.name))


def convert_card(src: Path, out: Path) -> None:
    lines, models = [], 0
    for line in src.read_text().splitlines(keepends=True):
        m = re.match(r"\.model\s+(\S+)\s+([np])mos\b", line, re.IGNORECASE)
        if m:
            models += 1
            lines.append(f".model {m.group(1)} bsimcmg type={1 if m.group(2).lower() == 'n' else -1}\n")
        elif line.startswith("+"):
            pairs = [f"{k}={v}" for k, v in re.findall(r"(\w+)\s*=\s*(\S+)", line)
                     if k.lower() not in DROPPED]
            if pairs:
                lines.append("+ " + " ".join(pairs) + "\n")
        else:
            lines.append(line)
    if models != 8:
        sys.exit(f"asap7_models.py: {src.name} has {models} models, expected the 8 ASAP7 devices")
    out.write_text("".join(lines))


if __name__ == "__main__":
    if len(sys.argv) != 4 or sys.argv[1] not in ("va", "card"):
        sys.exit(__doc__)
    (patch_va if sys.argv[1] == "va" else convert_card)(Path(sys.argv[2]), Path(sys.argv[3]))
