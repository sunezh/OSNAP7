#!/usr/bin/env python3
"""Install the OSNAP7 ASAP7 models without Nix.

    python3 models/build.py [--out DIR] [--compile] [--package FILE]

For machines without Nix; with Nix installed, `source env.sh` builds the models itself.
Needs Python 3.8+ and network access on the first run. Every download is checked against
the SHA-256 pinned in models/sources.json.

Linux x86-64   installs prebuilt models: the output of nix/models.nix, published as an
               OSNAP7 GitHub release asset (models/package.py makes it). No compiler
               needed. OpenVAF's own Linux release is not used by default because it needs
               a system-wide LLVM 21 (libLLVM.so.21.1).
macOS          compiles the models like nix/models.nix, with the official OpenVAF-Reloaded
(Apple Silicon release binary (it bundles LLVM) and the same conversion script. Needs a C
 or Intel)     compiler as `cc` (xcode-select --install). Not yet tested.
--compile      compiles on Linux too (needs LLVM 21's shared library installed).
--package FILE installs a prebuilt package from a local file instead of downloading it.

Output, by default pdk/asap7/libs.tech/ngspice (where env.sh looks):
  bsimcmg.osdi  asap7.lib  cards/  licenses/  build-info.txt
Downloads are kept in build/downloads/, so running it again needs no network. asap7.lib
holds absolute paths (ngspice needs that): run this again if the repository moves.
"""
import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import asap7_models  # noqa: E402  (the conversion shared with nix/models.nix)

DEFAULT_OUT = ROOT / "pdk/asap7/libs.tech/ngspice"
DOWNLOADS = ROOT / "build/downloads"
WORK = ROOT / "build/models-work"
MARKER = "build-info.txt"  # marks a folder this script may replace
PACKAGE_TOP = "osnap7-asap7-models"


def fail(message: str) -> None:
    sys.exit(f"build.py: {message}")


def platform_key() -> str:
    system, machine = platform.system(), platform.machine().lower()
    if system == "Linux" and machine in ("x86_64", "amd64"):
        return "linux-x86_64"
    if system == "Darwin" and machine in ("arm64", "aarch64"):
        return "macos-aarch64"
    if system == "Darwin" and machine == "x86_64":
        return "macos-x86_64"
    fail(f"no prebuilt models or OpenVAF release for {system} {machine}; "
         "use the Nix route instead (install Nix, then source env.sh)")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def model_inputs(pins: dict) -> dict:
    """Everything a model build depends on. A prebuilt package must match it exactly."""
    return {
        "asap7": {k: pins["asap7"][k] for k in ("repo", "rev", "dir", "files")},
        "bsimcmg": {k: pins["bsimcmg"][k] for k in ("repo", "rev", "dir", "files")},
        "openvaf": pins["openvaf"]["version"],
        "nixpkgs": pins["nixpkgs"]["rev"],
        "converter_sha256": sha256(HERE / "asap7_models.py"),
    }


def fetch(url: str, expected: str, dest: Path) -> Path:
    """Download url to dest, unless a file with the expected SHA-256 is already there."""
    if dest.is_file() and sha256(dest) == expected:
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    print(f"  downloading {url}")
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "osnap7-build"})
        with urllib.request.urlopen(request, timeout=120) as response, open(part, "wb") as f:
            shutil.copyfileobj(response, f)
    except OSError as error:
        part.unlink(missing_ok=True)
        fail(f"download failed: {url}: {error}")
    got = sha256(part)
    if got != expected:
        part.unlink()
        fail(f"checksum mismatch for {url}\n  expected {expected}\n  got      {got}")
    part.replace(dest)
    return dest


def fetch_files(pins: dict, name: str) -> Path:
    """Download the pinned files of one source; returns the folder that mirrors its tree."""
    src = pins[name]
    root = DOWNLOADS / name / src["rev"]
    for file, digest in src["files"].items():
        url = f"https://raw.githubusercontent.com/{src['repo']}/{src['rev']}/{src['dir']}{file}"
        fetch(url, digest, root / file)
    return root


def extract(archive: Path, dest: Path) -> None:
    """Extract a tar archive, refusing members that would land outside dest."""
    with tarfile.open(archive) as tar:
        if hasattr(tarfile, "data_filter"):  # Python 3.12+, and recent 3.8-3.11 updates
            tar.extractall(dest, filter="data")
            return
        base = dest.resolve()
        for member in tar.getmembers():
            target = (dest / member.name).resolve()
            link = None
            if member.issym():
                link = (target.parent / member.linkname).resolve()
            elif member.islnk():
                link = (dest / member.linkname).resolve()
            for path in (target, link):
                if path is not None and path != base and base not in path.parents:
                    fail(f"unsafe path in {archive.name}: {member.name}")
            if member.isdev():
                fail(f"device file in {archive.name}: {member.name}")
        tar.extractall(dest)


def install_prebuilt(pins: dict, key: str, package: Path) -> Path:
    """Fetch (or take) the prebuilt package, check it, and unpack it; returns its folder."""
    prebuilt = pins["prebuilt"]
    asset = prebuilt["assets"][key]
    if package is None:
        url = f"https://github.com/{prebuilt['repo']}/releases/download/{prebuilt['tag']}/{asset['file']}"
        package = fetch(url, asset["sha256"], DOWNLOADS / "prebuilt" / prebuilt["tag"] / asset["file"])
    elif sha256(package) != asset["sha256"]:
        fail(f"{package} is not the package pinned in models/sources.json (SHA-256 differs)")
    extract(package, WORK / "package")
    folder = WORK / "package" / PACKAGE_TOP
    inputs = folder / "inputs.json"
    if not inputs.is_file() or json.loads(inputs.read_text()) != model_inputs(pins):
        fail("the prebuilt package was built from other inputs than models/sources.json pins.\n"
             "  Maintainers: rebuild (source env.sh), run models/package.py and publish a new release.\n"
             "  Users: use the Nix route, or --compile if LLVM 21 is installed.")
    with open(folder / MARKER, "a") as f:
        f.write(f"Installed by models/build.py from {package.name} (release {prebuilt['tag']}).\n")
    return folder


def openvaf(pins: dict, key: str) -> tuple:
    """Fetch and unpack the pinned OpenVAF-Reloaded release; returns (binary, lib dir)."""
    release = pins["openvaf"]["releases"].get(key)
    if release is None:
        fail(f"OpenVAF-Reloaded publishes no release for {key}")
    archive = fetch(release["url"], release["sha256"],
                    DOWNLOADS / "openvaf" / release["url"].rsplit("/", 1)[1])
    dest = WORK / "openvaf"
    dest.mkdir(parents=True)
    extract(archive, dest)
    binaries = sorted(dest.glob("**/bin/openvaf-r"))
    if not binaries:
        fail(f"no bin/openvaf-r in {archive.name}")
    return binaries[0], binaries[0].parent.parent / "lib"


def compile_osdi(binary: Path, libdir: Path, va: Path, osdi: Path) -> None:
    env = dict(os.environ)
    for var in ("LD_LIBRARY_PATH", "DYLD_LIBRARY_PATH"):  # the release's lib/ folder
        env[var] = os.pathsep.join(p for p in (str(libdir), env.get(var, "")) if p)
    result = subprocess.run([str(binary), "--target_cpu", "generic", str(va), "-o", str(osdi)],
                            cwd=osdi.parent, env=env)
    for leftover in osdi.parent.iterdir():  # object files left next to the output
        if re.fullmatch(r"bsimcmg\.o\d*", leftover.name):
            leftover.unlink()
    # openvaf-r exits 0 even when its link step fails, leaving only object files behind.
    if result.returncode != 0 or not osdi.is_file():
        fail("openvaf-r did not produce bsimcmg.osdi. It needs a C compiler (`cc`), and on "
             "Linux LLVM 21's shared library (libLLVM.so.21.1).")
    if platform.machine().lower() in ("x86_64", "amd64") and shutil.which("objdump"):
        listing = subprocess.run(["objdump", "-d", str(osdi)], capture_output=True, text=True).stdout
        if "%zmm" in listing:
            fail("bsimcmg.osdi contains AVX-512 instructions: --target_cpu generic did not apply")


def compile_models(pins: dict, key: str) -> Path:
    """Build the models like nix/models.nix does; returns the finished folder."""
    if not shutil.which("cc"):
        fail("compiling needs a C compiler on PATH as `cc` "
             "(Linux: install gcc or clang; macOS: xcode-select --install)")
    asap7 = fetch_files(pins, "asap7")
    bsimcmg = fetch_files(pins, "bsimcmg")
    binary, libdir = openvaf(pins, key)
    stage = WORK / "out"
    (stage / "cards").mkdir(parents=True)
    (stage / "licenses").mkdir()
    asap7_models.patch_va(bsimcmg, WORK / "va")
    for corner in ("TT", "FF", "SS"):
        asap7_models.convert_card(asap7 / f"models/hspice/7nm_{corner}_160803.pm",
                                  stage / "cards" / f"7nm_{corner}.pm")
    shutil.copyfile(asap7 / "LICENSE", stage / "licenses/ASAP7-LICENSE")
    shutil.copyfile(bsimcmg / "LICENSE.txt", stage / "licenses/BSIM-CMG-LICENSE.txt")
    shutil.copyfile(bsimcmg / "NOTICE.txt", stage / "licenses/BSIM-CMG-NOTICE.txt")
    compile_osdi(binary, libdir, WORK / "va" / "bsimcmg.va", stage / "bsimcmg.osdi")
    (stage / MARKER).write_text(
        "Built by OSNAP7 models/build.py (compiled without Nix).\n"
        f"Platform:          {key}\n"
        f"OpenVAF-Reloaded:  {pins['openvaf']['version']} (official release binary)\n"
        f"ASAP7 cards:       {pins['asap7']['repo']} @ {pins['asap7']['rev']}\n"
        f"BSIM-CMG:          {pins['bsimcmg']['repo']} @ {pins['bsimcmg']['rev']}\n"
        "All inputs are pinned in models/sources.json.\n")
    return stage


def main() -> None:
    parser = argparse.ArgumentParser(description="Install the OSNAP7 ASAP7 models without Nix.")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT,
                        help=f"output folder (default: {DEFAULT_OUT.relative_to(ROOT)})")
    parser.add_argument("--compile", action="store_true",
                        help="compile instead of installing prebuilt models")
    parser.add_argument("--package", type=Path,
                        help="install this prebuilt package file instead of downloading it")
    args = parser.parse_args()
    out = args.out.expanduser().absolute()

    if any(c.isspace() for c in str(out)):
        fail(f"ngspice cannot use paths with spaces; put OSNAP7 (or --out) elsewhere: {out}")
    if out.is_symlink():
        fail(f"{out} is a Nix build link (made by env.sh), so the models are already built.\n"
             f"  To use build.py instead, remove the link first: rm {out}\n"
             "  (this removes only the link, not the Nix build)")
    if out.exists() and not (out / MARKER).is_file():
        fail(f"{out} exists and was not made by build.py; leaving it alone")

    key = platform_key()
    pins = json.loads((HERE / "sources.json").read_text())
    has_prebuilt = key in pins.get("prebuilt", {}).get("assets", {})
    if args.package and (args.compile or not has_prebuilt):
        fail(f"--package needs a prebuilt asset for {key} in models/sources.json, without --compile")
    compile_ = args.compile or not has_prebuilt

    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    if compile_:
        print(f"OSNAP7 build.py: compiling the ASAP7 models for {key}")
        folder = compile_models(pins, key)
    else:
        print(f"OSNAP7 build.py: installing prebuilt ASAP7 models for {key}")
        folder = install_prebuilt(pins, key, args.package.absolute() if args.package else None)

    # Replace the previous build.py output, then write asap7.lib for the final location.
    if out.exists():
        shutil.rmtree(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    shutil.move(str(folder), str(out))
    asap7_models.write_lib(out)
    shutil.rmtree(WORK)
    print(f"Done: {out}\nNext: source {ROOT}/env.sh")


if __name__ == "__main__":
    main()
