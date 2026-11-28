# OSNAP7: ASAP7 for Xschem

[ASAP7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7) is a 7 nm predictive FinFET PDK from ASU and ARM. OSNAP7 packages it for schematic work in **Xschem**, simulated with **ngspice**. It fits the UW-ASIC [TinyTapeout_Flows](https://github.com/UW-ASIC/TinyTapeout_Flows) template without changing it.

What you get:
- 8 transistor symbols;
- a corner block (tt / ff / ss);
- example testbenches;
- device models that run on any x86-64 CPU;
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
- **Bash only.** It must be *sourced*, not executed.
- **First run** builds the models in about a minute: it downloads a pinned nixpkgs, the ASAP7 repository and a prebuilt OpenVAF, then compiles the model (about 5 s). After that it only checks the build (about 2 s). Only the first run needs network access.
- **Re-run after every `./env.sh`.** The template shell sets `PDK=sky130A` each time it starts. Leaving and re-entering the template shell is also how you switch back to sky130.
- **Without the template:** source `env.sh` in any shell that has xschem and ngspice, then run `xschem` from `pdk/asap7/libs.tech/xschem/`.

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

The script runs headless and prints PASS/FAIL per check. It checks:
- the models;
- the hand-written decks against known values;
- a throwaway block built from your template clone's own schematic files (`make update-pdk` plus netlisting, the same way `make schematic` loads them);
- that every Xschem netlist simulates identically to its hand-written deck at tt, ff and ss.

Options:
- `TT_FLOWS=<path>` tests against a local template clone. Without it, the script clones the template from GitHub into `build/` on first use.
- `XSCHEM` / `NGSPICE` override the tools.

## How it works

| File | Role |
|---|---|
| `nix/models.nix` | Builds the models from pinned original sources: the ASAP7 cards from [asap7_pdk_r1p7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7), BSIM-CMG 111.0.0 from OpenVAF-Reloaded's source tree, and OpenVAF-Reloaded from nixpkgs (prebuilt on cache.nixos.org). Compiles `bsimcmg.osdi` with `openvaf-r --target_cpu generic` so it runs on any CPU of its architecture, and writes an `asap7.lib` whose sections load that OSDI themselves. |
| `nix/asap7_models.py` | Makes BSIM-CMG a 4-terminal device named `bsimcmg` and converts the ASAP7 HSPICE cards (BSIM-CMG 107) for it. Stops the build if the upstream text it edits ever changes. |
| `env.sh` | Builds the models into the link `pdk/asap7/libs.tech/ngspice` (which keeps them safe from Nix garbage collection) and exports `PDK_ROOT`, `PDK=asap7` and `ASAP7_MODELS`. |
| `pdk/asap7/libs.tech/xschem/xschemrc` | Sourced by the template's xschemrc through `$PDK_ROOT/$PDK`; it also works standalone. |
| `scripts/gen_symbols.py` | Generates the 8 transistor symbols. Change the script, not the `.sym` files. |
| `scripts/verify.sh`, `scripts/paper_check.py`, `scripts/decks/` | Checks: the headless installation check; the comparison with the ASAP7 paper; the hand-written reference netlists. |

The only requirements are Nix and network access on the first run; everything comes from GitHub and the official NixOS cache. nixpkgs is pinned to a nixos-unstable revision because only that branch packages OpenVAF; that revision is cached for x86-64 Linux, ARM Linux and Apple Silicon.

To update an input (nixpkgs, ASAP7):
1. Change its revision and hash in `nix/models.nix`.
2. Source `env.sh` again.
3. Run `scripts/verify.sh`. If the models changed on purpose, update its reference values.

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
| ENV-2 | Standalone use | For people with their own workflow who already have Xschem and ngspice 44 or newer: a guide to using the symbols and models in any Xschem setup, and a way to skip `verify.sh`'s template check. Optionally, prebuilt models (OSDI and cards) as a download, removing the need for Nix; that covers x86-64 Linux only unless more platforms are built. |
| ENV-3 | macOS | The template uses Homebrew there, and OSNAP7 currently needs Nix. Also needed: zsh support in `env.sh`, and a test of the model build on Apple Silicon (it already evaluates there, and OpenVAF is cached for it). |
| ENV-4 | Continuous integration | Run `scripts/verify.sh` (already fully headless) on every push. |
| ENV-5 | Layout viewing in KLayout | Register the ASAP7 KLayout tech, layer and DRC files that ship with the PDK. For learning and area estimates only; ASAP7 cannot be fabricated. |

**Project**

| Code | Task | Details |
|---|---|---|
| PRJ-1 | License | Choose a license for OSNAP7's own files. |

## Credits and licenses

- **ASAP7 PDK:** L.T. Clark et al., Arizona State University and ARM. BSD-3-Clause. Fetched from GitHub at build time, not stored here.
- **ASAP7 paper** (the source of the reference values): L.T. Clark et al., *Microelectronics Journal* 53 (2016) 105–115. It is paywalled at the publisher, but a copy ships in the PDK repository as `docs/mej_paper_asap7.pdf`.
- **BSIM-CMG Verilog-A:** UC Berkeley. ECL-2.0. Taken from OpenVAF-Reloaded's source tree, patched to 4 terminals (with a modification notice) and compiled locally by Nix, not stored here. The license texts are copied into the model build's `licenses/` folder.
- **Transistor symbol drawings:** adapted from [xschem_sky130](https://github.com/StefanSchippers/xschem_sky130), © 2021 Stefan Frederik Schippers, Apache-2.0. The notice is kept in every generated symbol.
- **OpenVAF-Reloaded (`openvaf-r`, from nixpkgs):** GPL-3.0-or-later. Used as a build tool only.
- **OSNAP7's own files:** no license chosen yet.
