# OSNAP7: ASAP7 for Xschem

[![CI](https://github.com/sunezh/OSNAP7/actions/workflows/ci.yml/badge.svg)](https://github.com/sunezh/OSNAP7/actions/workflows/ci.yml)

[ASAP7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7) is a 7 nm predictive FinFET PDK from ASU and ARM. OSNAP7 packages it for schematic work in **Xschem**, simulated with **ngspice**. A UW-ASIC [TinyTapeout_Flows](https://github.com/UW-ASIC/TinyTapeout_Flows) project selects it with one line (`PDK=asap7`), and the template's shell fetches it itself. It also works without the template ([Standalone use](#standalone-use-without-the-template)), on Linux and on macOS ([macOS](#macos)).

What you get:
- 8 transistor symbols;
- metal resistors and a metal finger (MOM) capacitor, estimated from ASAP7's published metal stack;
- a corner block (tt / ff / ss);
- example testbenches;
- device models for x86-64 and ARM Linux and for Apple Silicon, built with Nix or installed without it;
- a script that checks everything headlessly.

## Quick start

### In a TinyTapeout_Flows project

```bash
echo "PDK=asap7" > project.cfg     # once, at the project root; commit it with the project
./env.sh                           # the template shell, now with ASAP7
cd analog/<block>/build/schematic
make schematic
```
- **The shell fetches OSNAP7 itself:** the release pinned in `.flows/env/osnap7.nix`, with its prebuilt models. That takes seconds, and only the first time needs network access. No OSNAP7 clone is needed, on macOS either.
- **For one run without the file:** `./env.sh analog asap7`. Going back to sky130: remove the line, or run `./env.sh analog sky130A`. sky130 stays installed either way.
- **Analog only:** a mixed project gets a warning, because its digital targets need sky130, and a digital-only project is refused.

**Older project copies** (without `.flows/env/osnap7.nix`) have two options:
- **Copy the template's ASAP7 support into the project:** the new `.flows/env/osnap7.nix`, plus the changes to `.flows/env/shell.nix`, `env.sh`, `.flows/env/mac_shell.sh` and `.flows/env/Dockerfile`.
- **Use OSNAP7's own `env.sh`** after every `./env.sh`. On macOS, see [macOS](#macos) first.
  ```bash
  ./env.sh                                  # the template shell, sky130 as usual
  source /path/to/OSNAP7/env.sh             # this shell now uses ASAP7
  ```

In Xschem:
1. Place transistors from `asap7/` with **Shift+I** (or **Insert**), e.g. `asap7/nmos_rvt.sym`.
2. Put exactly one `asap7/corner.sym` at the top level of every testbench. It loads the models and selects the corner. With two, ngspice silently uses the first.
3. Netlist, then Simulate.

Notes on OSNAP7's `env.sh` (older template copies, and standalone use):
- **Requires ngspice 44 or newer.** The template shell provides 45. A distribution's older ngspice (e.g. `/usr/bin/ngspice`, version 42) can't load the models, and `env.sh` warns if that's the one on PATH.
- **bash or zsh.** It must be *sourced*, not executed.
- **First run** (with Nix) builds the models in about a minute: it downloads a pinned nixpkgs, the ASAP7 repository and a prebuilt OpenVAF, then compiles the model (about 5 s). After that it only checks the build (about 2 s). Only the first run needs network access.
- **Re-run after every `./env.sh`.** A template shell without ASAP7 support sets `PDK=sky130A` each time it starts. Leaving and re-entering the template shell is also how you switch back to sky130.
- **Without the template, or without Nix:** see [Standalone use](#standalone-use-without-the-template).
- **On macOS** the template shell is a Linux container that only sees the project folder: see [macOS](#macos).

### Standalone use (without the template)

For your own Xschem and ngspice setup. Requirements:
- **ngspice 44 or newer.** Ubuntu 25.10+, Debian 13, Fedora 42+, Arch, openSUSE Tumbleweed and Homebrew ship new enough versions; Ubuntu 22.04/24.04 and Debian 12 do not.
- **Xschem 3.x** (tested with 3.4.4, 3.4.6 and 3.4.7).
- **Either Nix or Python 3**, and bash or zsh.
- **A path without spaces** for OSNAP7: ngspice can't handle spaces in model paths.

1. **Get the models**, once:
   - With Nix: `source /path/to/OSNAP7/env.sh` builds them.
   - Without Nix: `python3 /path/to/OSNAP7/models/build.py`.
     - On Linux (x86-64 and ARM) and Apple Silicon it downloads prebuilt models (about 200 KB, checksum-verified); no compiler needed.
     - On Intel Macs it compiles them with OpenVAF's official release, which needs the Xcode command-line tools (`xcode-select --install`). This is untested.
     - On other platforms, use Nix.
     - The installed `asap7.lib` holds absolute paths. If you move the clone, run `build.py` again; `env.sh` refuses the old install and says so.
2. **Hook OSNAP7 into Xschem:** add this line to your `~/.xschem/xschemrc` (create the file if needed):
   ```tcl
   source /path/to/OSNAP7/pdk/asap7/libs.tech/xschem/xschemrc
   ```
   It only adds to Xschem's library path, so your own settings stay. Alternatively, start `xschem` in `pdk/asap7/libs.tech/xschem/`.
3. **Use the symbols** and the corner block as in the Quick start.
   - Netlists from Xschem contain absolute model paths, so they simulate in any shell.
   - Hand-written netlists use `$ASAP7_MODELS`, which `source /path/to/OSNAP7/env.sh` sets.
4. **Check the setup:** `scripts/verify.sh --no-template`.

### macOS

Tested on Apple Silicon (M1, macOS 15) in both setups below. Intel Macs are untested.

**In a TinyTapeout_Flows project:** 
On macOS the template's `./env.sh` runs the template's Linux (x86-64) environment in a Docker container, which sees only the project folder.
- **A template copy with ASAP7 support** needs nothing extra: `PDK=asap7` in `project.cfg`, as in the [Quick start](#in-a-tinytapeout_flows-project). The container fetches OSNAP7 and its prebuilt Linux models itself on each start, in seconds.
  - The first `./env.sh` after updating the template rebuilds the Docker image once. Any change to the template's `.nix` files does that.
- **An older template copy** needs OSNAP7 cloned into the project:

```bash
# One time setup
cd your/project/path
git clone https://github.com/sunezh/OSNAP7.git     # Clone into your project
echo "OSNAP7/" >> .gitignore     # Add OSNAP7 to .gitignore
./env.sh    # Enter nix shell
python3 OSNAP7/models/build.py

# Run everytime you enter the shell
source OSNAP7/env.sh
```

- `python3 OSNAP7/models/build.py` installs the prebuilt Linux models into the project folder, where they persist. The Nix route works too, but the container discards its build on exit, so it rebuilds on every start.

**Natively:** 
With your own ngspice and Xschem: follow [Standalone use](#standalone-use-without-the-template), with either Nix or `build.py`.
- ngspice 44 or newer with OSDI support (Homebrew's ngspice works).
- If your ngspice is built with OpenMP, as nixpkgs' is, put `set num_threads=1` in `~/.spiceinit`. Such builds start 8 threads and split every solver step of the ASAP7 devices over them. On macOS that makes small circuits about 20 to 40 times slower on an idle machine, and hundreds of times slower on a busy or small one, such as a CI runner. Homebrew's ngspice has no OpenMP.
- Xschem 3.x built against an X11 Tk, plus XQuartz for its GUI. Homebrew has no Xschem; MacPorts' works.
- `env.sh` works in zsh, the default shell, and in bash. `scripts/verify.sh` runs with macOS's own bash 3.2.

**Use one clone per platform.** A model folder installed in the container is for Linux, one installed natively is for macOS, and each holds its own absolute paths. `env.sh` refuses a folder installed for the other platform and says how to fix it. To use OSNAP7 both in the container and natively, use two clones.

**No spaces in the path:** iCloud Drive's folder (`~/Library/Mobile Documents/`) has one, so keep OSNAP7 elsewhere.

## Devices

| Symbol | Model | Vt flavour |
|---|---|---|
| `asap7/nmos_slvt.sym`, `asap7/pmos_slvt.sym` | `nmos_slvt`, `pmos_slvt` | super-low Vt |
| `asap7/nmos_lvt.sym`, `asap7/pmos_lvt.sym` | `nmos_lvt`, `pmos_lvt` | low Vt |
| `asap7/nmos_rvt.sym`, `asap7/pmos_rvt.sym` | `nmos_rvt`, `pmos_rvt` | regular Vt (the base device) |
| `asap7/nmos_sram.sym`, `asap7/pmos_sram.sym` | `nmos_sram`, `pmos_sram` | SRAM Vt |

### Sizing properties
- `nfin`: fins per finger. Default 1.
- `nf`: fingers.
- `mult`: multiplier.

Total width scales with nfin × nf × mult. All three scale the current exactly; for example, `nfin=2`, `nf=2` and `mult=2` each give twice the current of `nfin=1`. The gate length is fixed at 20 nm, as in ASAP7's own device cells: every symbol writes `l=20n`, and L is not a property.

### Pins and netlist
- Pins are D, G, S, B.
- Tie B to GND for NMOS and to VDD for PMOS unless you mean otherwise.
- The netlist line is `NM1 d g s b nmos_rvt l=20n nfin=1 nf=1 m=1`. The `N` prefix is required: the models are BSIM-CMG devices loaded through ngspice's OSDI interface, and ngspice rejects `M`.

### Operating conditions
- Nominal supply 0.7 V.
- Corners `tt`, `ff`, `ss` (the corner block's `corner` property).
- The model cards are centred on 25 °C.

### Reference currents
Saturation current per fin (TT, 25 °C, |Vgs| = |Vds| = 0.7 V), in µA:

| | SLVT | LVT | RVT | SRAM |
|---|---|---|---|---|
| NMOS | 49.1 | 43.3 | 35.9 | 26.5 |
| PMOS | 44.7 | 38.9 | 31.9 | 26.0 |

### Resistors and capacitors
ASAP7 has no passives of its own. These are **estimates from its published metal dimensions, not foundry data**; [Research/passives.md](Research/passives.md) has the sources and the accuracy.

| Symbol | Model | Properties |
|---|---|---|
| `asap7/res_metal.sym` | `res_m1` to `res_m9` | `model` (the metal layer), `w`, `l`, `mult` |
| `asap7/cap_mom.sym` | `cap_mom` | `w`, `l` (the area it covers), `bot`, `top` (lowest and highest metal layer), `mult` |

| Layers | Minimum `w` | Resistance at minimum `w` | Capacitance per layer |
|---|---|---|---|
| M1–M3 | 18 nm | 66.6 Ω/µm | 2.47 fF/µm² |
| M4–M5 | 24 nm | 31.8 Ω/µm | 1.85 fF/µm² |
| M6–M7 | 32 nm | 15.5 Ω/µm | 1.39 fF/µm² |
| M8–M9 | 40 nm | 9.0 Ω/µm | 1.11 fF/µm² |

- **Set `w` when you change a resistor's layer.** The symbol starts at M1's minimum of 18 nm, and nothing checks the width.
- **The capacitor's default stack,** M4 to M7, gives 6.5 fF/µm². Connect its SUB pin to GND.
- **Netlist lines:** `XR1 p m res_m1 w=18n l=1u m=1` and `XC1 p m sub cap_mom w=2u l=2u bot=4 top=7 m=1`.

## Hand-written netlists

One line loads the models and the device. Pass `l=20n` on every transistor, as the symbols do:

```spice
.lib "$ASAP7_MODELS/asap7.lib" tt
N1 out in vdd vdd pmos_rvt l=20n nfin=2
N2 out in 0 0 nmos_rvt l=20n nfin=2
X1 out 0 0 cap_mom w=1u l=1u bot=4 top=7
```

`scripts/decks/` has complete examples: `idsat.sp`, `inv.sp`, `ringosc.sp` and `passives.sp`. Run them with `ngspice -b`.

## Examples (`pdk/asap7/libs.tech/xschem/asap7_tests/`)

| Testbench | Shows |
|---|---|
| `test_nmos.sch`, `test_pmos.sch` | Idsat per fin for all four flavours; Id and gm/Id against Vgs |
| `test_inv.sch` | Inverter delay (tpHL, tpLH) into 1 fF |
| `test_ringosc.sch` | 5-stage ring oscillator built from the `inv.sch` cell; frequency at the chosen corner |
| `test_passives.sch` | Metal resistors, a MOM capacitor and an RC low-pass filter |

Each one prints its results and writes its waveforms to `<name>.raw` next to the netlist, where Xschem's waveform viewer looks for them. Started from Xschem's Simulate button, it also plots them.

## Limitations

- **Resistors and capacitors are estimates** ([details](Research/passives.md#5-limits)). They have no corners or mismatch, and resistors have no parasitic capacitance or end vias.
- **No other devices.** ASAP7 has no MIM capacitors, high-resistance film, inductors or diodes. Use Xschem's ideal `devices/res.sym`, `capa.sym` and `ind.sym`, or a transistor with drain and source tied as a MOS capacitor.
- **TT/FF/SS corners only.** There are no skewed corners and no mismatch or Monte Carlo data.
- **1/f noise is not calibrated.** Noise analysis works, but the ASAP7 cards set no flicker-noise parameters, so 1/f noise uses BSIM-CMG's built-in defaults. Treat low-frequency noise numbers as rough.
- **Accuracy against the ASAP7 paper** (run `python3 scripts/paper_check.py` for the full table). The cards were made for BSIM-CMG 107, which reproduces the paper's currents and thresholds. OSNAP7 runs them on BSIM-CMG 111, which describes the fin differently ([details](Research/resources.md#14-leakage-accuracy-mod-1)):
  - Drive current is 2–7% low.
  - Thresholds are within 17 mV.
  - **Channel leakage is low:** about 0.55× for NMOS and 0.8× for PMOS.
  - **NMOS off-current also includes gate-induced drain leakage,** 4–6 pA per fin. The cards specify it and 107 gives the same amount, but the paper's table evidently leaves it out. It matters most for SRAM NMOS: 4.9 pA in total, where the paper lists 1 pA.
  - Subthreshold swing and DIBL differ from the paper by up to 6% and about 20%, but BSIM-CMG 107 doesn't match the paper's values either, so the paper probably defines them differently. Compared with 107, swing is within 1% and DIBL is 7–10% low.
- **Schematic and simulation only.** No layout, DRC or LVS. ASAP7 cannot be fabricated, so TinyTapeout work stays on sky130.
- **Not included (yet):** standard cells, 3-terminal transistor symbols, and gm/Id annotation on the symbols.
- **The template's `make sim` doesn't work** while SpiceRack is unavailable upstream. Simulate from Xschem or with `ngspice -b`.

## Checking an installation

```bash
scripts/verify.sh            # add --render for SVG/PNG images of every testbench and symbol
python3 scripts/paper_check.py   # compares all 8 devices with the ASAP7 paper's device tables
python3 scripts/passives_check.py   # compares the resistor and capacitor estimates with published values
```

The script runs headless and prints PASS/FAIL per check. It runs 86 checks on x86-64 and 85 on ARM, where the AVX-512 check does not apply. Without Nix it runs 76 and 75, and fewer with `--no-template`. It needs bash 3.2 or newer. It checks:
- the models (Nix build or `build.py` install), including `env.sh`'s check that a `build.py` install is for this platform and location;
- the hand-written decks against known values;
- a throwaway block built from the template's own schematic files (`make update-pdk` plus netlisting, the same way `make schematic` loads them);
- a standalone setup: a throwaway home folder whose own `xschemrc` sources OSNAP7's, with no PDK variables set;
- that every Xschem netlist simulates identically to its hand-written deck at tt, ff and ss;
- with Nix, the PDK tree the template's shell uses (`nix/pdk.nix`): it must have the same models, and the template block must netlist and simulate with it.

Options:
- `--no-template` skips the template check, for machines without the template or network.
- `--no-xschem` checks only the models and the hand-written decks, with ngspice alone (21 checks on ARM and 22 on x86-64, one more each with Nix), for machines without Xschem.
- `TT_FLOWS=<path>` tests against a local template clone. Without it, the script clones the template from GitHub into `build/` on first use.
- `XSCHEM` / `NGSPICE` override the tools.
- `export PATH="$(nix-build nix/tools.nix --no-out-link)/bin:$PATH"` puts the reference tools on PATH: Xschem 3.4.7 and ngspice 45, from the same pinned nixpkgs as the models (ngspice only on macOS). On macOS this ngspice is slow with its default thread count; see [macOS](#macos).

The script runs ngspice with its own init file (`set num_threads=1`), so your `~/.spiceinit` does not affect the checks.

**Continuous integration** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs the script on every push and pull request, and weekly, on clean GitHub machines:

| Platform | Models | Tools | Checks |
|---|---|---|---|
| Linux x86-64 | Nix | pinned nixpkgs | all |
| Linux x86-64 (Ubuntu 26.04) | `build.py`, prebuilt | Ubuntu's ngspice and Xschem | all |
| ARM Linux | Nix | pinned nixpkgs | all |
| ARM Linux (Ubuntu 26.04) | `build.py`, prebuilt | Ubuntu's ngspice and Xschem | all |
| Apple Silicon | Nix; `build.py` prebuilt; `build.py --compile` | ngspice from nixpkgs or Homebrew | models and decks (`--no-xschem`): nixpkgs' Xschem is broken on macOS, and MacPorts has no prebuilt one |

Each Nix job also builds that platform's release package and compares it with the one `models/sources.json` pins. A difference is a warning on branches and a failure on release tags. Intel Macs are not tested.

## How it works

| File | Role |
|---|---|
| `models/sources.json` | Every pinned input, shared by both build routes: the 14 ASAP7 and BSIM-CMG source files with their SHA-256, the nixpkgs revision, OpenVAF-Reloaded's release binaries, and the prebuilt model packages. |
| `models/asap7_models.py` | Makes BSIM-CMG a 4-terminal device named `bsimcmg`, converts the ASAP7 HSPICE cards (BSIM-CMG 107) for it, and writes `asap7.lib`. Stops the build if the upstream text it edits ever changes. |
| `models/passives.py` | Writes the resistors and the MOM capacitor (`passives.spice`) into the finished model folder and includes them from `asap7.lib`, in both build routes. It holds their constants and sources. |
| `nix/models.nix` | The Nix route. Builds the models from the pinned files with OpenVAF-Reloaded from nixpkgs (prebuilt on cache.nixos.org), compiling `bsimcmg.osdi` with `--target_cpu generic` so it runs on any CPU of its architecture. `asap7.lib`'s sections load that OSDI themselves. |
| `models/build.py` | The route without Nix. Installs the prebuilt models on Linux (x86-64 and ARM) and Apple Silicon. On Intel Macs, or with `--compile`, it compiles them with OpenVAF-Reloaded's official release; on macOS it first re-signs that release's libraries, whose published signatures are invalid. OpenVAF's Linux release isn't used by default because it needs a system-wide LLVM 21. |
| `models/package.py` | For maintainers and CI: packs the Nix-built models into a reproducible release asset for `build.py` (one per platform), recording the inputs they were built from. `--check` compares a package with the pinned one; `--assets DIR` prints the `"assets"` block for `sources.json`. |
| `nix/tools.nix` | The reference tools (Xschem and ngspice) from the pinned nixpkgs, for CI and local checks, plus the Python that CI packs releases with (an archive's SHA-256 depends on the Python that compresses it). |
| `.github/workflows/ci.yml` | Continuous integration (see [Checking an installation](#checking-an-installation)) and the release packages. |
| `nix/pdk.nix` | The complete PDK tree (`asap7/libs.tech/xschem` and `ngspice`) that TinyTapeout_Flows' shell points `PDK_ROOT` at. The template pins an OSNAP7 release and imports this file. It uses the prebuilt package for the system (installed by `build.py --package`), otherwise `nix/models.nix`. |
| `env.sh` | For older template copies and standalone use. Uses the models `build.py` installed if present, after checking they were installed for this platform and location; otherwise builds them with Nix into the link `pdk/asap7/libs.tech/ngspice`, which keeps them safe from Nix garbage collection. Exports `PDK_ROOT`, `PDK=asap7` and `ASAP7_MODELS`. Works in bash and zsh. |
| `pdk/asap7/libs.tech/xschem/xschemrc` | Sourced by the template's xschemrc through `$PDK_ROOT/$PDK`, or by your own xschemrc. It only appends to the library path. |
| `scripts/gen_symbols.py` | Generates the 8 transistor symbols, the resistor and the capacitor. Change the script, not the `.sym` files. |
| `scripts/verify.sh`, `scripts/paper_check.py`, `scripts/passives_check.py`, `scripts/decks/` | Checks: the headless installation check; the comparison with the ASAP7 paper; the comparison of the resistors and capacitor with published values; the hand-written reference netlists. |
| `scripts/cmg107_check.py`, `nix/xyce.nix` | Compares BSIM-CMG 111 with 107, the version the cards were made for, and with the paper. BSIM-CMG 107 runs in Xyce, which `nix/xyce.nix` provides from the pinned nixpkgs. Only this script needs Xyce, and CI doesn't run it. |

Both routes download only from GitHub (and, with Nix, the official NixOS cache), and only on the first run. nixpkgs is pinned to a nixos-unstable revision because only that branch packages OpenVAF; that revision is cached for x86-64 Linux, ARM Linux and Apple Silicon.

To update an input (maintainers):
1. Change its revision and hashes in `models/sources.json`.
2. Source `env.sh` again (Nix rebuilds), then run `scripts/verify.sh`. If the models changed on purpose, update its reference values.
3. Push the change. CI builds the prebuilt package of every platform (Linux x86-64, ARM Linux, Apple Silicon) and prints the `"assets"` block for `models/sources.json` in the summary of its **Release packages** job. The packages are reproducible, so the same commit always gives the same block. `build.py` refuses a package whose recorded inputs no longer match the pins.
4. Replace `"assets"` under `"prebuilt"` in `models/sources.json` with that block, set `"tag"` to the new release tag (e.g. `v0.3.0`), commit, then push the commit and the tag.
5. On the tag, CI builds every package again and checks that each matches `models/sources.json`. It then creates a **draft** release with the packages and a `SHA256SUMS` file. Review the draft and publish it.

Every release pins its own tag in `"prebuilt"`, even when the models are unchanged. CI's tag check requires it, and the packages are then byte-identical to the previous release's. The template pins OSNAP7 releases in `.flows/env/osnap7.nix`: after a release, update its `version` and `sha256` there (`nix-prefetch-url --unpack https://github.com/sunezh/OSNAP7/archive/refs/tags/<tag>.tar.gz`).

Background research and design decisions: [Research/resources.md](Research/resources.md), and [Research/passives.md](Research/passives.md) for the resistors and capacitor.

## Future work

Task codes are stable; refer to them in issues, branches and commits (e.g. `MOD-3`).

**Schematic library**

| Code | Task | Details |
|---|---|---|
| LIB-1 | Standard cells | The ASAP7 `asap7sc7p5t` library as Xschem gate symbols backed by SPICE subcircuits (converted to `N`-prefix devices with `l=20n`). |
| LIB-2 | 3-terminal transistor symbols | Body set by a property, as in sky130's `nfet3_*`. |
| LIB-3 | Operating-point annotation | gm, Id and Vth shown on the symbols after a simulation. |

**Models**

| Code | Task | Details |
|---|---|---|
| MOD-1 | Leakage accuracy (**done**) | Compared with BSIM-CMG 107, the version the cards were made for (`scripts/cmg107_check.py`). The newer model is why channel leakage is low: it describes the fin differently. It is not why SRAM NMOS is 5× the paper: gate-induced drain leakage is the same in both versions, and the paper's table evidently leaves it out. The models are unchanged. See [Research/resources.md](Research/resources.md#14-leakage-accuracy-mod-1). |
| MOD-2 | Passive components (**done**) | Metal resistors on M1–M9 and a MOM capacitor, estimated from ASAP7's published metal dimensions and resistivities and compared with OpenROAD-flow-scripts' values (`scripts/passives_check.py`). MIM and MOS capacitors were left out: ASAP7 has no MIM layer, and a MOS capacitor is just a transistor with drain and source tied. See [Research/passives.md](Research/passives.md). |
| MOD-3 | Independence from EDA-Packaged (**done**) | The models are built from original sources only (see How it works). Outputs are identical to the previous EDA-Packaged-based build: same cards, same results. |

**Environment and tooling**

| Code | Task | Details |
|---|---|---|
| ENV-1 | Template integration (**done**) | A TinyTapeout_Flows project selects ASAP7 with `PDK=asap7` in `project.cfg` (or `./env.sh <type> asap7`), and the template's shell fetches a pinned OSNAP7 release itself (`nix/pdk.nix`), on Linux and in the macOS container. No `source env.sh` is needed (see the [Quick start](#in-a-tinytapeout_flows-project)). |
| ENV-2 | Standalone use (**done**) | Works without the template, with or without Nix (see [Standalone use](#standalone-use-without-the-template)). Without Nix, `models/build.py` installs prebuilt models on Linux x86-64 and Apple Silicon (since ENV-3) and compiles them on Intel Macs. `verify.sh --no-template` checks a standalone setup. |
| ENV-3 | macOS (**done**) | Works natively on Apple Silicon (prebuilt models from `build.py`, or Nix) and inside the template's Linux container (see [macOS](#macos)). Intel Macs are untested. |
| ENV-4 | Continuous integration (**done**) | `scripts/verify.sh` runs on every push for Linux x86-64, ARM Linux and Apple Silicon, with Nix and without. CI builds the prebuilt packages of all three platforms and drafts releases (see [Checking an installation](#checking-an-installation) and How it works). |
| ENV-5 | Layout viewing in KLayout | Set up KLayout for ASAP7. The PDK itself ships DRC rules only for Calibre (commercial); OpenROAD-flow-scripts has ASAP7 KLayout tech and layer files (`asap7.lyt`, `asap7.lyp`; license to check), and DRC would need porting or another source. For learning and area estimates only; ASAP7 cannot be fabricated. |

**Project**

| Code | Task | Details |
|---|---|---|
| PRJ-1 | License (**done**) | OSNAP7's own files are Apache-2.0 (see Credits and licenses). |

## Credits and licenses

- **ASAP7 PDK:** L.T. Clark et al., Arizona State University and ARM. BSD-3-Clause. Fetched from GitHub at build time, not stored here.
- **ASAP7 paper** (the source of the reference values): L.T. Clark et al., *Microelectronics Journal* 53 (2016) 105–115. It is paywalled at the publisher, but a copy ships in the PDK repository as `docs/mej_paper_asap7.pdf`.
- **BSIM-CMG Verilog-A:** UC Berkeley. ECL-2.0. Taken from OpenVAF-Reloaded's source tree, patched to 4 terminals (with a modification notice) and compiled by Nix or `build.py`, not stored in this repository. The prebuilt packages published as OSNAP7 release assets contain the compiled model with these license texts. The license texts are copied into the model build's `licenses/` folder. `models/asap7_models.py` quotes five lines of BSIM-CMG source (the warning its patch removes) under the same license.
- **Transistor symbol drawings:** adapted from [xschem_sky130](https://github.com/StefanSchippers/xschem_sky130), © 2021 Stefan Frederik Schippers, Apache-2.0. Every generated symbol keeps the original notice and says how OSNAP7 modified it.
- **OpenVAF-Reloaded (`openvaf-r`, from nixpkgs or its official release binaries):** GPL-3.0-or-later. Used as a build tool only.
- **OSNAP7's own files:** Apache-2.0 (see [LICENSE](LICENSE)), Copyright 2026 OSNAP7 contributors. The third-party parts listed above keep their own licenses.
