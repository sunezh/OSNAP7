#!/usr/bin/env python3
"""Package the ASAP7 models for an OSNAP7 GitHub release (maintainers only).

    python3 models/package.py [--models DIR] [--out DIR]

Packs bsimcmg.osdi, cards/ and licenses/ from a finished model build (default: the Nix
build that env.sh links at pdk/asap7/libs.tech/ngspice) into
    <out>/osnap7-asap7-models-<platform>.tar.gz          (default out: build/release)
The archive is reproducible (fixed file order, owner, permissions and timestamps), so the
same build always gives the same SHA-256. It also records the inputs the models were
built from (inputs.json); models/build.py refuses a package whose inputs no longer match
models/sources.json. asap7.lib is left out: build.py writes it for the folder where the
models get installed.

Afterwards: upload the archive as an asset of a GitHub release, then put the release tag
and the printed SHA-256 into models/sources.json under "prebuilt".
"""
import argparse
import gzip
import hashlib
import io
import json
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build  # noqa: E402  (platform names, pinned inputs)

TOP = "osnap7-asap7-models"


def main() -> None:
    parser = argparse.ArgumentParser(description="Package the ASAP7 models for a release.")
    parser.add_argument("--models", type=Path, default=build.DEFAULT_OUT,
                        help="finished model build (default: the env.sh model folder)")
    parser.add_argument("--out", type=Path, default=build.ROOT / "build/release")
    args = parser.parse_args()
    models = args.models.resolve()
    for required in ("bsimcmg.osdi", "cards/7nm_TT.pm", "cards/7nm_FF.pm", "cards/7nm_SS.pm",
                     "licenses/ASAP7-LICENSE", "licenses/BSIM-CMG-LICENSE.txt",
                     "licenses/BSIM-CMG-NOTICE.txt"):
        if not (models / required).is_file():
            build.fail(f"{models} has no {required}; build the models first (source env.sh)")

    # The package must hold the models of the current pins: check against a fresh Nix
    # evaluation when the folder is a Nix build.
    if args.models == build.DEFAULT_OUT and build.DEFAULT_OUT.is_symlink() and shutil.which("nix-build"):
        current = subprocess.run(["nix-build", str(build.ROOT / "nix/models.nix"), "--no-out-link"],
                                 capture_output=True, text=True).stdout.strip()
        if current != str(models):
            build.fail("the model folder is not the Nix build of the current pins; run `source env.sh` first")

    key = build.platform_key()
    pins = json.loads((HERE / "sources.json").read_text())
    extra = {
        "inputs.json": json.dumps(build.model_inputs(pins), indent=2, sort_keys=True) + "\n",
        "build-info.txt": (
            "OSNAP7 prebuilt ASAP7 models, built by nix/models.nix.\n"
            f"Platform:          {key}\n"
            f"OpenVAF-Reloaded:  {pins['openvaf']['version']} (nixpkgs {pins['nixpkgs']['rev'][:12]})\n"
            f"ASAP7 cards:       {pins['asap7']['repo']} @ {pins['asap7']['rev']}\n"
            f"BSIM-CMG:          {pins['bsimcmg']['repo']} @ {pins['bsimcmg']['rev']}\n"
            "bsimcmg.osdi is compiled from BSIM-CMG 111.0.0 as modified by OSNAP7\n"
            "(models/asap7_models.py: 4 terminals, module renamed bsimcmg); see licenses/.\n"
            "The exact inputs are in inputs.json.\n"),
    }

    files = sorted(p for p in models.rglob("*") if p.is_file() and p.name != "asap7.lib")
    args.out.mkdir(parents=True, exist_ok=True)
    archive = args.out / f"{TOP}-{key}.tar.gz"
    raw = io.BytesIO()
    with gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as gz, \
            tarfile.open(fileobj=gz, mode="w", format=tarfile.PAX_FORMAT) as tar:

        def add(name: str, data: bytes, mode: int) -> None:
            info = tarfile.TarInfo(f"{TOP}/{name}")
            info.size, info.mode, info.mtime = len(data), mode, 0
            info.uid = info.gid = 0
            info.uname = info.gname = ""
            tar.addfile(info, io.BytesIO(data))

        entries = [(p.relative_to(models).as_posix(), p.read_bytes(),
                    0o755 if p.name.endswith(".osdi") else 0o644) for p in files]
        entries += [(name, text.encode(), 0o644) for name, text in extra.items()]
        for name, data, mode in sorted(entries):
            add(name, data, mode)
    archive.write_bytes(raw.getvalue())

    digest = hashlib.sha256(raw.getvalue()).hexdigest()
    print(f"{archive}\n  size   {len(raw.getvalue())} bytes\n  sha256 {digest}\n"
          f"Next: upload it as an asset of a GitHub release, then set models/sources.json\n"
          f'  "prebuilt": tag = <the release tag>, assets.{key} = '
          f'{{"file": "{archive.name}", "sha256": "{digest}"}}')


if __name__ == "__main__":
    main()
