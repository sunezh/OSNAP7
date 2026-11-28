# OSNAP7: ASAP7 for Xschem

[ASAP7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7) is a 7 nm predictive FinFET PDK from ASU and ARM. OSNAP7 packages it for schematic work in **Xschem**, simulated with **ngspice**. It fits the UW-ASIC [TinyTapeout_Flows](https://github.com/UW-ASIC/TinyTapeout_Flows) template without changing it, and also works without the template ([Standalone use](#standalone-use-without-the-template)), on Linux and on macOS ([macOS](#macos)).

What you get:
- 8 transistor symbols;
- a corner block (tt / ff / ss);
- example testbenches;
- device models that run on any x86-64 CPU and on Apple Silicon, built with Nix or installed without it;
- a script that checks everything headlessly.

## Quick start (in a TinyTapeout_Flows project)

```bash
./env.sh                                  # the template shell, sky130 as usual
source /path/to/OSNAP7/env.sh             # this shell now uses ASAP7
cd analog/<block>/build/schematic
make schematic
```
Note: the above must be done everytime you re-enter the nix shell.

In Xschem:
1. Place transistors from `asap7/` with **Shift+I** (or **Insert**), e.g. `asap7/nmos_rvt.sym`.
2. Put exactly one `asap7/corner.sym` at the top level of every testbench. It loads the models and selects the corner. With two, ngspice silently uses the first.
3. Netlist, then Simulate.

Notes on `env.sh`:
- **Requires ngspice 44 or newer.** The template shell provides 45. A distribution's older ngspice (e.g. `/usr/bin/ngspice`, version 42) can't load the models, and `env.sh` warns if that's the one on PATH.
- **bash or zsh.** It must be *sourced*, not executed.
- **First run** (with Nix) builds the models in about a minute: it downloads a pinned nixpkgs, the ASAP7 repository and a prebuilt OpenVAF, then compiles the model (about 5 s). After that it only checks the build (about 2 s). Only the first run needs network access.
- **Re-run after every `./env.sh`.** The template shell sets `PDK=sky130A` each time it starts. Leaving and re-entering the template shell is also how you switch back to sky130.
- **Without the template, or without Nix:** see [Standalone use](#standalone-use-without-the-template).
- **On macOS** the template shell is a Linux container that only sees the project folder: see [macOS](#macos).

## Standalone use (without the template)

For your own Xschem and ngspice setup. Requirements:
- **ngspice 44 or newer.** Ubuntu 25.10+, Debian 13, Fedora 42+, Arch, openSUSE Tumbleweed and Homebrew ship new enough versions; Ubuntu 22.04/24.04 and Debian 12 do not.
- **Xschem 3.x** (tested with 3.4.4, 3.4.6 and 3.4.7).
- **Either Nix or Python 3**, and bash or zsh.
- **A path without spaces** for OSNAP7: ngspice can't handle spaces in model paths.

1. **Get the models**, once:
   - With Nix: `source /path/to/OSNAP7/env.sh` builds them.
   - Without Nix: `python3 /path/to/OSNAP7/models/build.py`.
     - On Linux x86-64 and Apple Silicon it downloads prebuilt models (about 200 KB, checksum-verified); no compiler needed.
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

## macOS

Tested on Apple Silicon (M1, macOS 15) in both setups below. Intel Macs are untested.

**In a TinyTapeout_Flows project.** On macOS the template's `./env.sh` runs the template's Linux (x86-64) environment in a Docker container, which sees only the project folder.
- Clone OSNAP7 inside the project folder, so the container can see it, and add it to the project's `.gitignore`.
- In the template shell, install the models once with `python3 OSNAP7/models/build.py`. It installs the prebuilt Linux models into the project folder, where they persist. The Nix route works too, but the container discards its build on exit, so it rebuilds on every start.
- Then `source OSNAP7/env.sh` after every `./env.sh`, as on Linux.

**Natively,** with your own ngspice and Xschem: follow [Standalone use](#standalone-use-without-the-template), with either Nix or `build.py`.
- ngspice 44 or newer with OSDI support (Homebrew's ngspice works).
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

## Hand-written netlists

One line loads the models and the device. Pass `l=20n` on every transistor, as the symbols do:

```spice
.lib "$ASAP7_MODELS/asap7.lib" tt
N1 out in vdd vdd pmos_rvt l=20n nfin=2
N2 out in 0 0 nmos_rvt l=20n nfin=2
```

`scripts/decks/` has complete examples: `idsat.sp`, `inv.sp` and `ringosc.sp`. Run them with `ngspice -b`.

## Examples (`pdk/asap7/libs.tech/xschem/asap7_tests/`)

| Testbench | Shows |
|---|---|
| `test_nmos.sch`, `test_pmos.sch` | Idsat per fin for all four flavours; Id and gm/Id against Vgs |
| `test_inv.sch` | Inverter delay (tpHL, tpLH) into 1 fF |
| `test_ringosc.sch` | 5-stage ring oscillator built from the `inv.sch` cell; frequency at the chosen corner |

Each one prints its results and writes its waveforms to `<name>.raw` next to the netlist, where Xschem's waveform viewer looks for them. Started from Xschem's Simulate button, it also plots them.

## Limitations

- **FinFETs only.** ASAP7 has no resistors, capacitors, inductors or diodes. Use Xschem's ideal `devices/res.sym`, `capa.sym` and `ind.sym`, or MOS capacitors.
- **TT/FF/SS corners only.** There are no skewed corners and no mismatch or Monte Carlo data.
- **1/f noise is not calibrated.** Noise analysis works, but the ASAP7 cards set no flicker-noise parameters, so 1/f noise uses BSIM-CMG's built-in defaults. Treat low-frequency noise numbers as rough.
- **Accuracy against the ASAP7 paper** (run `python3 scripts/paper_check.py` for the full table):
  - Drive current is 2–7% low.
  - Thresholds are within 17 mV.
  - Subthreshold swing is within 6%.
  - DIBL is about 20% high.
  - **Leakage is rough:** most off-currents are 0.6–0.9× the paper's. SRAM NMOS is 5×, because BSIM-CMG's gate-induced drain leakage adds about 4–6 pA per fin.
- **Schematic and simulation only.** No layout, DRC or LVS. ASAP7 cannot be fabricated, so TinyTapeout work stays on sky130.
- **Not included (yet):** standard cells, 3-terminal transistor symbols, and gm/Id annotation on the symbols.
- **The template's `make sim` doesn't work** while SpiceRack is unavailable upstream. Simulate from Xschem or with `ngspice -b`.

## Checking an installation

```bash
scripts/verify.sh            # add --render for SVG/PNG images of every testbench and symbol
python3 scripts/paper_check.py   # compares all 8 devices with the ASAP7 paper's device tables
```

The script runs headless and prints PASS/FAIL per check: 58 checks on x86-64, and 57 on ARM, where the AVX-512 check does not apply (fewer with `--no-template`). It needs bash 3.2 or newer. It checks:
- the models (Nix build or `build.py` install), including `env.sh`'s check that a `build.py` install is for this platform and location;
- the hand-written decks against known values;
- a throwaway block built from the template's own schematic files (`make update-pdk` plus netlisting, the same way `make schematic` loads them);
- a standalone setup: a throwaway home folder whose own `xschemrc` sources OSNAP7's, with no PDK variables set;
- that every Xschem netlist simulates identically to its hand-written deck at tt, ff and ss.

Options:
- `--no-template` skips the template check, for machines without the template or network.
- `TT_FLOWS=<path>` tests against a local template clone. Without it, the script clones the template from GitHub into `build/` on first use.
- `XSCHEM` / `NGSPICE` override the tools.

## How it works

| File | Role |
|---|---|
| `models/sources.json` | Every pinned input, shared by both build routes: the 14 ASAP7 and BSIM-CMG source files with their SHA-256, the nixpkgs revision, OpenVAF-Reloaded's release binaries, and the prebuilt model packages. |
| `models/asap7_models.py` | Makes BSIM-CMG a 4-terminal device named `bsimcmg`, converts the ASAP7 HSPICE cards (BSIM-CMG 107) for it, and writes `asap7.lib`. Stops the build if the upstream text it edits ever changes. |
| `nix/models.nix` | The Nix route. Builds the models from the pinned files with OpenVAF-Reloaded from nixpkgs (prebuilt on cache.nixos.org), compiling `bsimcmg.osdi` with `--target_cpu generic` so it runs on any CPU of its architecture. `asap7.lib`'s sections load that OSDI themselves. |
| `models/build.py` | The route without Nix. Installs the prebuilt models on Linux x86-64 and Apple Silicon. On Intel Macs, or with `--compile`, it compiles them with OpenVAF-Reloaded's official release; on macOS it first re-signs that release's libraries, whose published signatures are invalid. OpenVAF's Linux release isn't used by default because it needs a system-wide LLVM 21. |
| `models/package.py` | For maintainers: packs the Nix-built models into a reproducible release asset for `build.py` (one per platform), recording the inputs they were built from. |
| `env.sh` | Uses the models `build.py` installed if present, after checking they were installed for this platform and location; otherwise builds them with Nix into the link `pdk/asap7/libs.tech/ngspice`, which keeps them safe from Nix garbage collection. Exports `PDK_ROOT`, `PDK=asap7` and `ASAP7_MODELS`. Works in bash and zsh. |
| `pdk/asap7/libs.tech/xschem/xschemrc` | Sourced by the template's xschemrc through `$PDK_ROOT/$PDK`, or by your own xschemrc. It only appends to the library path. |
| `scripts/gen_symbols.py` | Generates the 8 transistor symbols. Change the script, not the `.sym` files. |
| `scripts/verify.sh`, `scripts/paper_check.py`, `scripts/decks/` | Checks: the headless installation check; the comparison with the ASAP7 paper; the hand-written reference netlists. |

Both routes download only from GitHub (and, with Nix, the official NixOS cache), and only on the first run. nixpkgs is pinned to a nixos-unstable revision because only that branch packages OpenVAF; that revision is cached for x86-64 Linux, ARM Linux and Apple Silicon.

To update an input (maintainers):
1. Change its revision and hashes in `models/sources.json`.
2. Source `env.sh` again (Nix rebuilds), then run `scripts/verify.sh`. If the models changed on purpose, update its reference values.
3. Run `python3 models/package.py` on each platform with a prebuilt package (Linux x86-64 and Apple Silicon), publish the archives as assets of one new GitHub release, and put the new tag and the SHA-256s under `"prebuilt"` in `models/sources.json`. `build.py` refuses a package whose recorded inputs no longer match the pins.

Background research and design decisions: [Research/resources.md](Research/resources.md).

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
| MOD-1 | Leakage accuracy | Off-currents differ from the paper by up to 5×, mostly from gate-induced drain leakage. Compare against BSIM-CMG 107, the version the cards were made for, to see whether the newer model is the cause. |
| MOD-2 | Passive components | ASAP7 has no resistors or capacitors. Derive metal resistors and MOM capacitors from the BEOL stack (M1–M9) and add MOS capacitors from the FinFETs. The paper gives geometry (widths, pitches, aspect ratios) but no Ω/□ or F/area, so these are estimated from assumed copper resistivity and dielectric constant. OpenROAD-flow-scripts' ASAP7 per-layer R/C can provide or cross-check the numbers. The results are estimates, not foundry data. |
| MOD-3 | Independence from EDA-Packaged (**done**) | The models are built from original sources only (see How it works). Outputs are identical to the previous EDA-Packaged-based build: same cards, same results. |

**Environment and tooling**

| Code | Task | Details |
|---|---|---|
| ENV-1 | Template integration | Let TinyTapeout_Flows select the PDK itself (e.g. `./env.sh analog asap7` or `PDK=asap7` in a project's config) and fetch OSNAP7, so `source env.sh` is no longer needed after every `./env.sh`. |
| ENV-2 | Standalone use (**done**) | Works without the template, with or without Nix (see [Standalone use](#standalone-use-without-the-template)). Without Nix, `models/build.py` installs prebuilt models on Linux x86-64 and Apple Silicon (since ENV-3) and compiles them on Intel Macs. `verify.sh --no-template` checks a standalone setup. |
| ENV-3 | macOS (**done**) | Works natively on Apple Silicon (prebuilt models from `build.py`, or Nix) and inside the template's Linux container (see [macOS](#macos)). Intel Macs are untested. |
| ENV-4 | Continuous integration | Run `scripts/verify.sh` (already fully headless) on every push, and build and publish the prebuilt model packages (`models/package.py`) for each platform. |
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
