#!/usr/bin/env python3
"""Package the ASAP7 models for an OSNAP7 GitHub release (maintainers only).

    python3 models/package.py [--models DIR] [--out DIR] [--check]
    python3 models/package.py --assets DIR [--tag TAG]

Packs bsimcmg.osdi, cards/ and licenses/ from a finished model build (default: the Nix
build that env.sh links at pdk/asap7/libs.tech/ngspice) into
    <out>/osnap7-asap7-models-<platform>.tar.gz          (default out: build/release)
The archive is reproducible (fixed file order, owner, permissions and timestamps), so the
same build always gives the same SHA-256. It also records the inputs the models were
built from (inputs.json); models/build.py refuses a package whose inputs no longer match
models/sources.json. asap7.lib and passives.spice are left out: build.py writes them in the
folder where the models get installed.

--check        afterwards, compare the archive with the package models/sources.json pins
               for this platform; exit status 1 if it differs or none is pinned.
--assets DIR   (no packing) print the "assets" block of models/sources.json for the
               archives in DIR, as CI does after building every platform.
--tag TAG      with --assets: also require that sources.json pins exactly these archives
               under this release tag, as CI does before drafting a release.

Releases (CI does the building; see .github/workflows/ci.yml): copy the "assets" block
from a CI run into models/sources.json, set "tag", commit, then push the tag. CI rebuilds
every package, checks it with --assets --tag and drafts the release for publishing.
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


def load_pins() -> dict:
    return json.loads((HERE / "sources.json").read_text())


def assets(directory: Path, tag) -> None:
    """Print the sources.json "assets" block for the archives in directory; with a tag,
    exit 1 unless sources.json pins exactly these archives under that tag."""
    archives = sorted(directory.glob(f"{TOP}-*.tar.gz"))
    if not archives:
        build.fail(f"no {TOP}-<platform>.tar.gz archives in {directory}")
    block = {a.name[len(TOP) + 1:-len(".tar.gz")]: {"file": a.name, "sha256": build.sha256(a)}
             for a in archives}
    print('"assets": ' + json.dumps(block, indent=2))
    if tag is None:
        return
    prebuilt = load_pins()["prebuilt"]
    problems = []
    if prebuilt["tag"] != tag:
        problems.append(f'models/sources.json pins "tag": "{prebuilt["tag"]}", not {tag}')
    for key in sorted(set(block) | set(prebuilt["assets"])):
        pinned, built = prebuilt["assets"].get(key), block.get(key)
        if built is None:
            problems.append(f"{key}: pinned in models/sources.json, but no archive was built")
        elif pinned is None:
            problems.append(f"{key}: built, but not pinned in models/sources.json")
        elif pinned != built:
            problems.append(f"{key}: built {built['sha256']}, but models/sources.json pins "
                            f"{pinned['sha256']} ({pinned['file']})")
    if problems:
        build.fail(f"the archives do not match models/sources.json for release {tag}:\n  "
                   + "\n  ".join(problems))
    print(f"All {len(block)} archives match models/sources.json for release {tag}.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Package the ASAP7 models for a release.")
    parser.add_argument("--models", type=Path, default=build.DEFAULT_OUT,
                        help="finished model build (default: the env.sh model folder)")
    parser.add_argument("--out", type=Path, default=build.ROOT / "build/release")
    parser.add_argument("--check", action="store_true",
                        help="compare the archive with the package sources.json pins")
    parser.add_argument("--assets", type=Path, metavar="DIR",
                        help="print the sources.json assets block for the archives in DIR")
    parser.add_argument("--tag", help="with --assets: require that sources.json pins them as TAG")
    args = parser.parse_args()
    if args.tag and not args.assets:
        build.fail("--tag needs --assets DIR")
    if args.assets:
        assets(args.assets, args.tag)
        return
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

    files = sorted(p for p in models.rglob("*")
                   if p.is_file() and p.name not in ("asap7.lib", build.passives.NAME))
    args.out.mkdir(parents=True, exist_ok=True)
    archive = args.out / f"{TOP}-{key}.tar.gz"
    raw = io.BytesIO()
    # compresslevel explicitly: Python's default has changed (9 up to 3.14, 6 in the Python
    # of CI's macOS runner), and another level gives other bytes and another SHA-256.
    with gzip.GzipFile(fileobj=raw, mode="wb", compresslevel=9, mtime=0) as gz, \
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
    print(f"{archive}\n  size   {len(raw.getvalue())} bytes\n  sha256 {digest}")
    pinned = pins.get("prebuilt", {}).get("assets", {}).get(key)
    if pinned is None:
        state = f"models/sources.json pins no package for {key} yet"
    elif pinned == {"file": archive.name, "sha256": digest}:
        state = f"identical to the package models/sources.json pins (release {pins['prebuilt']['tag']})"
    else:
        state = (f"differs from the package models/sources.json pins for {key} "
                 f"({pinned['sha256']}, release {pins['prebuilt']['tag']}): a new release is needed")
    print(f"  {state}")
    if args.check and not state.startswith("identical"):
        sys.exit(1)


if __name__ == "__main__":
    main()
