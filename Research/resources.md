# ASAP7 → Xschem: Research

Research for the OSNAP7 project (goal: everything needed to do ASAP7 schematic work in Xschem, fitted to the TinyTapeout_Flows template). Written 2026-11-27. Unless marked otherwise, every number was measured with ngspice-45 on x86-64 Linux, on a CPU without AVX-512. Throwaway prototypes are not part of the repo.

## 1. Key findings

1. **Models exist; Xschem material does not.** EDA-Packaged's `asap7` package already turns the ASAP7 HSPICE cards into BSIM-CMG cards that ngspice can load via OSDI. It has no Xschem symbols, no xschemrc and no testbenches. That gap is what OSNAP7 fills.
2. **The template needs no changes.** The template's schematic `xschemrc` resolves the PDK as `$PDK_ROOT/$PDK` from the environment and sources `$PDK_ROOT/$PDK/libs.tech/xschem/xschemrc`. An open_pdks-style ASAP7 tree, selected by exporting `PDK_ROOT`/`PDK` after entering the template shell, worked end to end with an unmodified copy of that xschemrc: correct netlist, and ngspice-45 simulated it.
3. **A portable OSDI is cheap.** `openvaf-r --target_cpu generic` compiles BSIM-CMG in about 13 s. The result has 0 AVX-512 instructions, runs on any x86-64 CPU and gives the expected currents. The cached build (461 AVX-512 instructions) crashes ngspice on CPUs without AVX-512 with `internal error -- illegal instruction`.
4. **Instances need the `N` prefix in ngspice.** That applies to both NMOS and PMOS. `M` fails with "incorrect model type", because these are OSDI devices, not built-in MOSFETs.
5. **The model can load itself.** `pre_osdi` inside a `.control` block within each `.lib` section works. A netlist then needs only `.lib <path>/asap7.lib tt`, the same one-line usage as sky130.
6. **The sky130 symbol drawings can be reused directly** (Apache-2.0). Their properties (W/L, area/perimeter formulas, X-subcircuit naming) must be replaced with FinFET ones (`nfin`, `nf`, `m`, model, prefix `N`).

## 2. Resources and inventory

*Sections 2–7 describe the first implementation, which took its inputs from EDA-Packaged. Since MOD-3 the inputs come from their original sources (§10); the outputs are identical.*

| Resource | Where | Version | License | Role |
|---|---|---|---|---|
| ASAP7 package (`asap7`) | [OmarSiwy/EDA-Packaged](https://github.com/OmarSiwy/EDA-Packaged) → `nix/asap7.nix`, pinned at 13c09bb; package version `1.7-unstable-2024-07-18` | asap7_pdk_r1p7 @ 58d72c9 | PDK BSD-3; BSIM-CMG VA ECL-2.0; KLayout files BSD-2/BSD-3 | Model cards, BSIM-CMG Verilog-A, ngspice `.lib`, DRM, paper |
| OpenVAF-reloaded (`openvaf-r`) | EDA-Packaged `nix/openvaf.nix` (arpadbuermen/OpenVAF @ 2e06643, LLVM 18) | unstable-2026 | GPL-3.0 (tool only) | Compiles `bsimcmg.va` to `bsimcmg.osdi` |
| ngspice | nixpkgs 25.11 (template shell) | 45 | BSD-3 | Simulator. Older distribution packages (e.g. ngspice-42) cannot load the models (§4). |
| Xschem | nixpkgs 25.11 (template shell) | 3.4.7 (also tested with 3.4.4) | GPL-2.0 | Schematic capture |
| sky130 Xschem library | [xschem_sky130](https://github.com/StefanSchippers/xschem_sky130), as installed by volare at `$PDK_ROOT/sky130A/libs.tech/xschem` | volare sky130 fa87f8f | Apache-2.0, © 2021 Stefan Frederik Schippers | Symbol drawings and library conventions to adapt |
| TinyTapeout_Flows | [UW-ASIC/TinyTapeout_Flows](https://github.com/UW-ASIC/TinyTapeout_Flows), `main` @ 77aa98a | — | — | Target workflow |
| ASAP7 DRM | `docs/asap7_drm_201207a.pdf` in the public [asap7_pdk_r1p7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7) repo | 2012-07a | BSD-3 | Device and layer facts |
| ASAP7 paper | L.T. Clark et al., "ASAP7: A 7-nm finFET predictive process design kit", *Microelectronics Journal* 53 (2016) 105–115. Paywalled at the publisher; a copy ships in the same repo as `docs/mej_paper_asap7.pdf` | — | — | VDD, gate length, Vt flavours |

EDA-Packaged is a third-party repository; the template uses it too. OSNAP7 pins revision 13c09bb, so the models stay reproducible as long as that revision remains on GitHub. Its prebuilt downloads come from the public `omarsiwy` cachix cache; without that cache, Nix builds OpenVAF from source.

### Contents of the `asap7` package (7 MB)

```
models/hspice/7nm_{TT,FF,SS}.pm    original HSPICE cards (level=72, BSIM-CMG 107)
models/bsimcmg/bsimcmg.va + *.include   BSIM-CMG 111.0.0, module renamed `bsimcmg`,
                                   thermal node made internal → 4 terminals d g s e
models/cards/7nm_{TT,FF,SS}.pm     cards rewritten as `.model <name> bsimcmg type=±1`
                                   (level, version, capmod, coremod, nseg dropped)
models/ngspice/asap7.lib           `.lib tt|ff|ss` → `.include <abs store path>/cards/…`
models/espice/asap7.lib            same for ESPice (adds `.hdl`)
models/osdi/bsimcmg.osdi           compiled for the CI machine's CPU (AVX-512)
docs/ (DRM, paper)  klayout/ (DRC, lyp, lyt)  cdslib/  asap7ssc7p5t_05/ (3 Virtuoso cells)
```

## 3. ASAP7 devices

- **FinFETs only.** The 8 models are `nmos_{slvt,lvt,rvt,sram}` and `pmos_{slvt,lvt,rvt,sram}`. RVT is the base device. SLVT, LVT and SRAMVT come from threshold-adjust masks (DRM Table 2.1.1).
- **Not in the PDK:** resistors, capacitors, inductors, diodes, BJTs and thick-oxide devices. For passives, use Xschem's ideal `devices/res.sym`, `capa.sym` and `ind.sym`; for realistic capacitors, use MOS capacitors.
- **Corners:** TT, FF and SS only. There are no skewed corners (FS/SF) and no mismatch or Monte Carlo data. Temperature is set with `.temp`.
- **Nominal VDD is 0.7 V** (paper).
- **Single fixed gate length.** The paper says SADP allows one fixed Lg, and DRM rule GATE.W.1 fixes the drawn gate width at exactly 20 nm. The cards default to `l=21n`, but ASAP7's own Cadence cells always netlist `l=20n` (fixed, not editable), so OSNAP7 does the same. Other geometry: `tfin=6.5n`, `hfin=32n`, `fpitch=27n`.
- **Card switches:** `igcmod=1` (gate leakage on), `gidlmod=1`, `rdsmod=0`, `rgatemod=0`, `shmod=0`, `geomod=1`, `bulkmod=1`, `tnom=25`.
- **BSIM-CMG instance parameters that matter for schematics:**
  - `nfin`: fins per finger (real-valued, but physically an integer).
  - `nf`: fingers (integer ≥ 1).
  - `m`: multiplier. OpenVAF provides it, and it was verified.
  - `l`: fixed at `20n`, as ASAP7's own cells pass it (decided during implementation).

  The remaining instance parameters (`nrs`, `nrd`, `aseo`, `adeo`, …) default to 0 and are not needed for schematic work.

### Measured characteristics

ngspice-45 with the locally compiled generic OSDI, 25 °C, |Vgs| = |Vds| = 0.7 V, per fin (µA). These values were measured with the card's default L (21 nm). With the final `l=20n` they are 1.3–2.6% higher; the current values are in the README.

| Corner | nmos_slvt | nmos_lvt | nmos_rvt | nmos_sram | pmos_slvt | pmos_lvt | pmos_rvt | pmos_sram |
|---|---|---|---|---|---|---|---|---|
| TT | 48.6 | 42.8 | 35.4 | 26.1 | 43.8 | 38.0 | 31.1 | 25.4 |
| FF | | | 45.5 | | | | 41.0 | |
| SS | | | 27.6 | | | | 23.7 | |

- The ordering is as expected: SLVT > LVT > RVT > SRAM, and FF > TT > SS.
- **Scaling** (`nmos_lvt`, 27 °C): `nfin=1` gives 42.77 µA. `nfin=2`, `nf=2` and `m=2` each give 85.55 µA (exactly 2×).
- **Operating-point values** are readable as `@<device>[ids|gm|gds|vth|vdssat|cggi|…]`. Example: `nmos_rvt nfin=4` at Vgs = 0.45 V, Vds = 0.7 V gives Ids = 35.7 µA, gm = 360.5 µS, gds = 7.17 µS, Vth = 0.353 V, Vdsat = 0.148 V, Cgg = 87 aF, gm/Id = 10.1 V⁻¹.
- **Inverter** (nfin=2 each, 1 fF load, 0.7 V, TT): tpHL = 7.4 ps, tpLH = 8.6 ps.

## 4. Simulator: ngspice-45 + OSDI

| Fact | Status |
|---|---|
| OSDI instances use prefix `N` for both NMOS and PMOS; `M` gives "incorrect model type" | Verified |
| `pre_osdi <file>` in a `.control` block loads the model before the netlist is parsed | Verified |
| `pre_osdi` inside a `.lib` section works, so a one-line `.lib … tt` is enough | Verified |
| Environment variables expand in `pre_osdi` and `.lib` paths (`$ASAP7_ROOT/…`) | Verified |
| Environment variables do *not* expand in `.spiceinit` `set` lines | Observed in earlier testing, not re-tested |
| Several `.control` blocks in one netlist work (model loading + user analysis) | Verified |
| No dependence on a user `~/.spiceinit` (for example, `set ngbehavior=hsa` is not required) | Verified with an empty HOME |
| The cached OSDI crashes ngspice on a CPU without AVX-512: `internal error -- illegal instruction` | Verified |
| `openvaf-r --target_cpu generic bsimcmg.va -o bsimcmg.osdi`: about 13 s, 0 AVX-512 instructions, results identical | Verified |
| `openvaf-r` exits 0 even if its link step fails, so check that the `.osdi` exists | From the EDA-Packaged comments |
| `pre_osdi` running twice (e.g. two `.lib` sections in one netlist) | Verified later: harmless, but with two corners ngspice silently keeps the first |
| AC and noise analysis work with the OSDI device (common-source test: 8.2 dB gain; output noise 503 nV/√Hz at 1 kHz, 20 nV/√Hz at 100 MHz) | Verified (during implementation) |
| openvaf-r writes OSDI 0.4, which ngspice loads from version 44. ngspice-42 rejects it and does not expand environment variables in `.lib` paths | Verified |
| OpenVAF-reloaded language limits (rejected builtins; `@(cross)`/`@(timer)` silently ignored) do not affect BSIM-CMG | From its source |

## 5. Xschem

### Library conventions (open_pdks / sky130)
- Each PDK has a tree `$PDK_ROOT/$PDK/libs.tech/xschem/` containing an `xschemrc`, symbol folders (e.g. `sky130_fd_pr/`) and testbenches (`sky130_tests/`). Models live in `libs.tech/ngspice/`.
- The sky130 `xschemrc` sets `SKYWATER_MODELS` and the library path. Symbols are referenced as `sky130_fd_pr/nfet_01v8.sym`.

### Anatomy of a sky130 MOSFET symbol (`nfet_01v8.sym`)
- The `K {}` block holds `type=nmos`, `format=`, `template=` and `spiceprefix=X`. sky130 devices are subcircuits, so the netlist line is `X… sky130_fd_pr__<model>`.
- Pins are `B 5` boxes in the order D, G, S, B. `@pinlist` emits them in that order, which matches BSIM-CMG's `d g s e`.
- The drawing uses `L`/`P`/`A` primitives, plus `T` texts for name, model and size.
- Two hidden `tcleval` texts read gm and Id from ngspice using sky130 subcircuit paths (`@m.<path>xm1.msky130_fd_pr__…`). They do not carry over to ASAP7.

### What carries over to ASAP7
- **Kept unchanged:** the drawing, the pin boxes and the label texts.
- **Replaced:**
  - `format="@spiceprefix@name @pinlist @model nfin=@nfin nf=@nf m=@mult"`
  - `template="name=M1 nfin=… nf=1 mult=1 model=<flavour> spiceprefix=N"`
  - the size text (`nfin=@nfin nf=@nf`, `m=@mult`)
- **Removed:** W, L, ad/as/pd/ps, nrd/nrs, sa/sb/sd and the gm/Id hooks.
- **Corner symbol:** sky130's `corner.sym` is a `netlist_commands` symbol that uses `tcleval` over `$::SKYWATER_MODELS`. The ASAP7 version needs only `.lib $::ASAP7_MODELS/asap7.lib @corner` (if the `.lib` loads the model itself), with corners tt/ff/ss and `only_toplevel=true`.

### Prototype (throwaway, not in the repo)
- `nmos_rvt.sym` and `pmos_rvt.sym` were generated from the sky130 drawings. With `corner.sym` and an inverter testbench, Xschem produced:
  ```
  NM1 OUT IN VDD VDD pmos_rvt nfin=2 nf=1 m=1
  NM2 OUT IN 0 0 nmos_rvt nfin=2 nf=1 m=1
  .control / pre_osdi …/bsimcmg.osdi / .endc
  .lib …/asap7.lib tt
  ```
  ngspice-45 simulated it (delays in §3).
- An SVG export (converted to PNG) showed the symbols rendering correctly.

### Headless use (for verification)
- **Netlist:** `xschem -n -s -q -x -r [-o <dir>] <file.sch>`. Run it from the block's `build/schematic/` so the template's `./xschemrc` is the one loaded, exactly as with `make schematic`.
- **Image:** `xschem -q -x -r --svg --plotfile <out.svg> <file.sch>`, then `inkscape --export-type=png` (Inkscape is in the template shell). The images can be inspected for visual checks.
- **GUI:** not exercised during research.

## 6. Template integration (TinyTapeout_Flows `main` @ 77aa98a)

- **Documented analog flow** (`docs/src/content/Flows/Analog.ts`): `make schematic` (Xschem), then simulate (`make spice`, or Xschem's own Simulate), then layout (KLayout/Magic), then DRC/LVS. For ASAP7 only the first two steps apply.
- **Block creation** (`make AddAnalogBlock`) copies `.flows/analog/build/schematic/*`, including `xschemrc`, into `analog/<block>/build/schematic/`. Each block therefore carries its own copy of the template xschemrc.
- **`make schematic`** checks that `$PDK_ROOT/$PDK` exists (`update-pdk`), then runs `xschem ../../schematics/<top>.sch` from `build/schematic/`. Xschem loads `./xschemrc`, which:
  1. reads `PDK_ROOT`/`PDK` from the environment (defaults `~/.volare`, `sky130A`);
  2. sources `$PDK_ROOT/$PDK/libs.tech/xschem/xschemrc`;
  3. resets `XSCHEM_LIBRARY_PATH`;
  4. appends the block's `schematics/`, `symbols/`, `../library`, its dependencies, `${XSCHEM_SHAREDIR}/xschem_library` and `$PDK_PATH/libs.tech/xschem`;
  5. sets `SKYWATER_MODELS`/`SKYWATER_STDCELLS` (harmless for ASAP7).
- **The shell resets the PDK.** `.flows/env/shell.nix` exports `PDK=sky130A` and `PDK_ROOT=~/.volare` every time the shell is entered. ASAP7 must therefore be selected *after* entering the shell (e.g. by sourcing an OSNAP7 env script) and again after each re-entry.
- **`make spice`** runs `ngspice -b` on `netlist/*.spice` (hand-written or DeSpice netlists, not Xschem's output in `build/schematic/spice/`). With the model loading inside the `.lib` file, those netlists need only the one `.lib` line.
- **Not usable with ASAP7:**
  - `make sim` needs SpiceRack (disabled upstream).
  - The netlist-first tools (`cktimg_to_xschem.py`, `xschem_sky130.json`) are specific to sky130 and also disabled.
  - Layout, DRC, LVS and TinyTapeout: ASAP7 cannot be fabricated, has no Magic tech file, and its official decks are Calibre-only.
- The template's `env.sh` runs `cachix use omarsiwy`, so the EDA-Packaged `asap7` and `openvaf` packages download prebuilt.

## 7. Getting the models self-contained

| Option | How | Pros | Cons |
|---|---|---|---|
| **A: build on EDA-Packaged outputs** | Small OSNAP7 derivation takes `asap7` (cards, VA) and `openvaf` from a *pinned* EDA-Packaged revision, compiles a generic `bsimcmg.osdi` and writes an `asap7.lib` with the model loading built in | Nothing modified upstream; downloads only 7 MB + openvaf from cachix; about 13 s local compile; reproducible | Depends on EDA-Packaged's output layout (pinning protects against changes) |
| B: reimplement | Fetch asap7_pdk_r1p7 and the BSIM-CMG VA; redo the card conversion | Fully independent | Duplicates about 100 lines of conversion logic plus the openvaf packaging |
| C: override EDA-Packaged's derivation | `overrideAttrs` with `--target_cpu generic` | One small change | Rebuilds the whole package; breaks if upstream restructures |

Recommendation: **A**.
- `nix-build … -o pdk/asap7/libs.tech/ngspice` creates a garbage-collection root, which also fixes the "unprotected store path" problem.
- `builtins.getFlake` needs `--extra-experimental-features flakes`; the template's `env.sh` already passes that.

## 8. Standard cells (deferred)

- **What they are:** digital gates with layout, timing and SPICE views. In Xschem they are gate symbols that simulate through their SPICE subcircuits. They are not needed for transistor-level schematics.
- **Where they are:** the ASAP7 library (asap7sc7p5t, about 2.8 GB, also vendored in OpenROAD-flow-scripts `platforms/asap7`) is not in the `asap7` package.
- **Later:** turning its netlist views into ngspice subcircuits (with the `N`-prefix FinFETs) plus generated symbols would be a separate, additive library. Which netlist views it has needs checking when this is picked up.

## 9. Open points carried into the plan

- **Gate length:** fixed by the PDK. Do not show `L` on symbols. Resolved during implementation: the symbols write `l=20n`, as the PDK's own cells do.
- **Default `nfin`:** 1 (minimum device), changed per instance.
- **Operating-point annotation** (gm/Id/Vth shown on the symbol after a run): ngspice exposes the values (§3), but Xschem's back-annotation needs the device paths and saved vectors. Optional extra.
- **3-terminal variants** (bulk as a property, like sky130's `nfet3_*`): convenience only. Optional extra.
- **OSNAP7's own license:** Apache-2.0 (see section 12). The adapted drawings are Apache-2.0 and need attribution kept.
- **Untested during research:** loading the OSDI twice (later verified: the first corner wins); Xschem GUI interaction (left to a manual check).

## 10. Building the models from original sources (MOD-3)

Goal: produce the same models without EDA-Packaged, taking every input from its original source. Researched 2026-11-27. Implemented the same day in `nix/models.nix` and `nix/asap7_models.py` (moved to `models/` by ENV-2): the converted cards are byte-identical to EDA-Packaged's, and all reference results are unchanged.

| Input | Original source | Notes |
|---|---|---|
| ASAP7 model cards | [asap7_pdk_r1p7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7) `models/hspice/7nm_{TT,FF,SS}_160803.pm` | HEAD is 58d72c9 (unchanged since 2024-07-18), the same revision EDA-Packaged pins. 3.4 MB repository, BSD-3-Clause. |
| BSIM-CMG 111.0.0 Verilog-A | `integration_tests/BSIMCMG/` in the OpenVAF-Reloaded source (as packaged in nixpkgs, tag `v24.0.1mob`) | Byte-identical to EDA-Packaged's copy apart from its patch (below). ECL-2.0. |
| OpenVAF-Reloaded | nixpkgs `openvaf` 24.0.1 (binary `openvaf-r`) | Only in nixos-unstable; not in nixos-25.11 or 26.05. At unstable revision 2786a2a7 it is prebuilt on cache.nixos.org for x86_64-linux, aarch64-linux and aarch64-darwin. GPL-3.0-or-later (build tool only). |

### Findings

- **Same results.** The BSIM-CMG source compiled with nixpkgs' `openvaf-r --target_cpu generic` (about 5 s) and paired with the same cards reproduces the reference Idsat of all eight devices to every printed digit. It contains no AVX-512 instructions.
- **Output format unchanged.** The result is still OSDI 0.4, so the ngspice ≥ 44 requirement stays.
- **Linker required.** nixpkgs' `openvaf-r` links the `.osdi` with the system C compiler, so the build needs one. It exits 0 when linking fails, so the build must check that the `.osdi` exists.
- **The 4-terminal patch** applied by EDA-Packaged is small:
  - rename `module bsimcmg_va(d, g, s, e, t)` to `module bsimcmg(d, g, s, e)`, so the model type matches the cards' `bsimcmg` and the thermal node `t` becomes internal;
  - remove the `$port_connected(t)` warning block in `bsimcmg_body.include`;
  - add a modification notice, as ECL-2.0 requires.
- **The card conversion** is equally small:
  - each `.model <name> nmos|pmos level = 72` becomes `.model <name> bsimcmg type=1|-1`;
  - the parameters BSIM-CMG 111 no longer declares (`level`, `version`, `capmod`, `coremod`, `nseg`) are dropped;
  - everything else is copied unchanged.
- **Licensing.** EDA-Packaged has no license, so its conversion script cannot be reused. An independent implementation is needed; the transformation itself is described above.
- **Effect on users:** none. Model names, the `bsimcmg` model type, the `asap7.lib` sections and the generated netlists all stay the same. The template keeps using EDA-Packaged for its own tools.

## 11. Standalone use without the template (ENV-2)

Target users already have Xschem and ngspice installed and use their own workflow. Researched 2026-11-27.

### Tool versions in distributions (Repology, November 2026)

| Distribution | ngspice | Xschem |
|---|---|---|
| Ubuntu 22.04 / 24.04 | 36 / 42 (too old) | 2.8.1 / 3.4.4 |
| Ubuntu 25.10 / 26.04 | 44.2 / 45.2 | 3.4.4 |
| Debian 12 / 13 | 39.3 (too old) / 44.2 | 2.8.1 / 3.4.4 |
| Fedora 41 / 42 / 43 | 43 (too old) / 44.2 / 45.2 | 3.1.0 |
| Arch, openSUSE Tumbleweed | 47 | — |
| Homebrew / MacPorts | 47 / 46 | — / 3.4.6 |
| nixpkgs | 45 | 3.4.7 |

- **ngspice ≥ 44 is the real constraint** (OSDI 0.4). Older LTS releases (Ubuntu 22.04/24.04, Debian 12) ship versions that cannot load the models.
- **Xschem:** OSNAP7's files use format 1.2. Tested with 3.4.4 and 3.4.7. sky130's symbols, written for Xschem 3.0.0, use the same format, so 3.x should work. 2.x is untested and unlikely to work.

### Hooking OSNAP7 into an existing Xschem setup

- Xschem reads the system `xschemrc`, then the user's (`~/.xschem/xschemrc`, or `./xschemrc` in the start directory). `XSCHEM_LIBRARY_PATH` stays unset unless an rc file sets it, in which case Xschem applies its defaults.
- **A user `xschemrc` can include OSNAP7's** with `source <OSNAP7>/pdk/asap7/libs.tech/xschem/xschemrc`. `[info script]` then still points at OSNAP7's file, so the models are found.
- **Problem:** OSNAP7's `xschemrc` currently *resets* `XSCHEM_LIBRARY_PATH`. Inside the template this is harmless, because the template resets the path again afterwards. Sourced from a user's own `xschemrc`, it would discard paths set before it. It should append instead, and add `xschem_library` (the `devices/` symbols the testbenches use) only if it is missing.
- **The corner symbol needs the Tcl variable `ASAP7_MODELS`.** Sourcing OSNAP7's `xschemrc` sets it.

### Getting the models without Nix

- **`.include` paths in a `.lib` resolve relative to the `.lib` file, but `pre_osdi` paths resolve relative to ngspice's working directory.** A model folder can therefore keep relative card paths, but the OSDI path must be absolute or use an environment variable. A model folder that is copied or downloaded needs one install step that writes its own location into `asap7.lib`. Netlists generated by the corner symbol use absolute paths already.
- **OpenVAF-Reloaded publishes release binaries** on GitHub for linux-x86_64, macos-aarch64, macos-x86_64 and Windows. The latest is v24.0.2mob; v24.0.1mob matches the nixpkgs version.
  - **The Linux archive is not self-contained** (found during implementation; an earlier version of this note said otherwise). Its `lib/libLLVM.so.21.1` is only a link to `../../x86_64-linux-gnu/libLLVM.so.21.1`, so the binary runs only where LLVM 21 is installed in that location, as Ubuntu's `libllvm21` package does. The macOS archives do bundle `libLLVM.dylib`, plus `libz3` and `libzstd`.
  - OpenVAF's own download site (fides.fe.uni-lj.si) also offers Linux builds under different version labels (e.g. `20260616-…`, `llvm18-osdi_0.4-…`). Whether they are self-contained was not checked.
  - **An OSDI file built by OpenVAF has no shared-library dependencies at all** (no `NEEDED` entries, not even libc). A prebuilt `bsimcmg.osdi` therefore runs on any Linux of its architecture with a suitable ngspice.
  - It links with the system linker: `ld` on Linux, `clang` on macOS (§13; an earlier version of this note said "the system C compiler").
  - This allows a build route without Nix: download the pinned release (checksum-verified), fetch the pinned ASAP7 cards and BSIM-CMG source, and run the same `asap7_models.py` conversion and `--target_cpu generic` compile. The requirements are Python 3, a C compiler and network access once.
  - Whether its output matches the Nix build was not tested during research.
- **Prebuilt model downloads** (OSDI, cards, `asap7.lib`) would need no compiler at all. But they need a publishing process and one build per platform (x86-64 Linux, ARM Linux, two macOS variants). That fits naturally after continuous integration (ENV-4).
- **Shells:** `env.sh` is bash-only. Standalone users on zsh (the macOS default, and common on Linux) need either bash or a zsh-compatible `env.sh`. This overlaps with ENV-3.

### Outcome (implemented 2026-11-27)

- **Linux without Nix: prebuilt models.** OSNAP7 publishes the Nix-built models (OSDI, cards, licenses; about 230 KB) as a GitHub release asset, made reproducibly by `models/package.py`. `models/build.py` installs that package after checking its SHA-256, and refuses it if the inputs recorded inside no longer match `models/sources.json`. This needs no compiler, no LLVM and no Nix.
- **macOS without Nix:** `build.py` compiles with OpenVAF's official release, which bundles LLVM. Tested under ENV-3: the release needs its libraries re-signed first (§13).
- **One pin file.** `models/sources.json` pins the 14 source files by SHA-256 at fixed commits, fetched from raw.githubusercontent.com rather than as repository archives, whose checksums GitHub does not guarantee. Both `nix/models.nix` and `build.py` use these same files.
- **`xschemrc` appends** to `XSCHEM_LIBRARY_PATH` instead of resetting it. Xschem sets its default path before reading any user `xschemrc`, so the defaults and the user's own entries survive.
- **`env.sh` works in bash and zsh**, and uses whichever model route is present.
- **ngspice cannot use model paths that contain spaces**, even quoted, so OSNAP7 must live in a path without spaces. `env.sh`, `build.py` and `asap7_models.py lib` check for this.


## 12. License for OSNAP7's own files (PRJ-1)

The chosen license is Apache-2.0. This section checks that it fits everything in the repository and everything OSNAP7 builds or publishes.

| Content | Origin | Its license | Fit with Apache-2.0 |
|---|---|---|---|
| Scripts, `env.sh`, `xschemrc`, Nix file, test schematics, decks, documentation | Written for OSNAP7 | Apache-2.0 | Covered directly. |
| Transistor symbol drawings | Adapted from xschem_sky130 | Apache-2.0 | Same license. Section 4(b) requires modified files to say they were changed; every generated symbol carries the original copyright line, the license line and a "Modified for OSNAP7" note. xschem_sky130 has no NOTICE file, so Section 4(d) adds nothing. |
| Five lines of BSIM-CMG source inside the converter | BSIM-CMG 111.0.0 (the `$port_connected(t)` warning, used as the search text that the patch removes) | ECL-2.0 | ECL-2.0 is Apache-2.0 with a narrower patent grant and is compatible. The excerpt is tiny and functional; crediting it in the README is enough. |
| ASAP7 cards, BSIM-CMG model, compiled `bsimcmg.osdi` | Fetched at build time; also inside the prebuilt release package | BSD-3-Clause, ECL-2.0 | Not stored in the repository. The release package carries their license texts. OSNAP7's license covers only its own files. |
| OpenVAF-Reloaded | Build tool | GPL-3.0-or-later | Output of a compiler is not covered by the compiler's license, so the GPL does not reach the models or OSNAP7. |

Practical points:
- **The LICENSE file is the unmodified official text**, including its appendix. The copyright line belongs in the README or file headers, not inside the license text.
- **Per-file headers are optional.** A root `LICENSE` and a statement in the README are common practice and enough for a small repository.
- **No NOTICE file.** Under Section 4(d), a NOTICE file binds everyone who redistributes the work, so it is only worth adding when there are attributions that must travel with copies. The README credits already serve that purpose.
- **Editing `models/asap7_models.py` invalidates published prebuilt packages.** `build.py` compares a package's recorded inputs, which include the converter's SHA-256, with the current files. A license header there would make `build.py` refuse the existing release until a new package is published.


## 13. macOS (ENV-3)

Tested 2026-11-28 on Apple Silicon (M1, macOS 15.8) with ngspice 47 (Homebrew), Xschem 3.4.6 (MacPorts, Tk built for X11), Apple clang 17, Python 3.9.6 (shipped with the Xcode command-line tools), Nix 2.36 and Docker Desktop 4.99. Intel Macs were not tested.

### Two different setups

- **The template on macOS is Linux in a container.** On macOS, TinyTapeout_Flows uses Homebrew only to install XQuartz and Docker Desktop. It builds an image from `nixos/nix` as linux/amd64, with the template's whole environment baked in (about 15 GB). It runs that image with `--rm`, mounting the project folder at `/workspace` plus `~/.cache/nix` and `~/.volare`. On Apple Silicon this runs under Rosetta emulation.
  - OSNAP7 must sit inside the project folder, or the container cannot see it.
  - The image keeps the template's environment, but anything added while the container runs is lost on exit. The Nix route would therefore download OpenVAF and LLVM again on every start. `models/build.py` installs the prebuilt Linux package into the mounted folder, where it persists.
- **Native macOS** means standalone use with the user's own ngspice and Xschem.

### Native macOS: tools and shell

- **ngspice:** ngspice 47 enables OSDI unless it is configured with `--disable-osdi`, and Homebrew's formula does not disable it. Homebrew's ngspice 47 loads the models.
- **Xschem:** Homebrew has no Xschem, and its Tcl/Tk is built for Aqua without X11, which Xschem cannot use. nixpkgs marks Xschem as broken on Darwin. MacPorts' `xschem` (it requires `tk +x11` and `cairo +x11`) works, and Xschem's own documentation describes a source build against XQuartz.
- **Headless netlisting** (`xschem -n -s -q -x -r`) needs no X server. With `-x`, Xschem starts plain Tcl instead of Tk. It works with `DISPLAY` unset and XQuartz not running.
- **bash 3.2:** `/bin/bash` on macOS is 3.2.57, which has no associative arrays. Under `set -u`, `declare -A X=([key]=…)` aborts the script with `key: unbound variable`. Everything else a POSIX-style test script typically needs works with the BSD tools:
  - `awk` (version 20200816) compares `-v` values numerically;
  - `sed` with basic regular expressions;
  - `env -u`;
  - `readlink -f` (macOS 12.3 and newer);
  - git 2.39;
  - GNU make 3.81, which is enough for the template's `update-pdk` target.
- **zsh and bash:** `env.sh` works under zsh 5.9 and under `/bin/bash` 3.2.
- **File system:** APFS is case-insensitive by default. No two file names in OSNAP7 differ only by case.
- **Paths with spaces:** iCloud Drive's folder (`~/Library/Mobile Documents/…`) contains one. OSNAP7 refuses such paths (§11).

### OpenVAF-Reloaded's macOS release

- **The Apple Silicon archive (v24.0.1mob) does not run as published.** Its bundled `libLLVM.dylib`, `libz3.4.16.dylib` and `libzstd.1.dylib` fail `codesign --verify` with "code or signature have been modified". Their install names were evidently rewritten after signing. Apple Silicon kills any process that loads such code (SIGKILL, exit status 137), so even `openvaf-r --version` dies without a message. The `openvaf-r` binary itself is validly signed (ad hoc).
- **Re-signing the libraries ad hoc fixes it:** `codesign --force --sign - lib/*.dylib`. `codesign` is part of macOS. This was not reported upstream as of 2026-11-28; the only macOS issue there is the one that added macOS support. The Intel archive was not checked.
- **Library lookup:** the binary finds its libraries through `@executable_path/../lib`, so `DYLD_LIBRARY_PATH` is not needed. A leftover rpath points to a Homebrew LLVM 22 install that does not have to exist.
- **Linking:** `openvaf-r` links with `clang -dynamiclib` on macOS. On Linux it calls `ld` directly. Both come from its source (`openvaf/linker`).
- **Downloads:** files fetched with Python's `urllib` get no `com.apple.quarantine` attribute, so Gatekeeper does not get involved.
- **Result:** BSIM-CMG compiles in 1.3 s. The `.osdi` is an arm64 Mach-O library, signed ad hoc by the linker, and depends only on `/usr/lib/libSystem.B.dylib`.

### Nix on macOS

- The pinned nixpkgs revision has OpenVAF prebuilt for aarch64-darwin on cache.nixos.org. The first build downloads 294 MiB (1.3 GiB unpacked) and builds only the model derivation locally, in about 2¼ minutes in total.
- The Nix-built `.osdi` also depends only on `libSystem`, so it can be packed as a prebuilt macOS package. The converted cards are byte-identical to the `build.py` route's.
- **Reproducibility:** `nix-build --check` reports the model build as not deterministic on macOS, but the check itself causes the difference.
  - A Mach-O library records its own path as its install name, and the linker derives the library's UUID from the contents, which include that name.
  - A check build runs under a temporary output path that Nix rewrites afterwards. Only the UUID (16 bytes) and the ad-hoc signature covering it differ.
  - A real rebuild at the same store path is bit-identical, and so is a package made from it.

### Results on Apple Silicon

| Route | Checks passed | Notes |
|---|---|---|
| `build.py`, compiling with the re-signed OpenVAF release | 57/57 | The AVX-512 check applies to x86-64 only. The test script needed a replacement for its associative array. |
| `build.py`, prebuilt Apple Silicon package (packed from the Nix build) | 57/57 | No compiler needed |
| Nix | 57/57 | Same values as the `build.py` route |
| Template container, `build.py` with the prebuilt Linux package | 58/58 | Once the test ignores the Fontconfig message below. Before that, 50/58: 8 false failures, with every netlist simulating and matching its deck. |

The values match the x86-64 Linux references to within 0.01%. For example, TT saturation current n_slvt is 49.123 µA/fin (reference 49.12), the inverter's tphl is 7.290 ps and the TT ring oscillator runs at 34.22 GHz.

### One model folder per platform and location

- A model folder installed by `build.py` inside the container holds a Linux `.osdi`, and its `asap7.lib` uses `/workspace` paths. It sits in the same project folder that native macOS sees. `env.sh` only checks that `asap7.lib` exists, so on the Mac it reports ASAP7 as enabled, and ngspice then fails with `Could not find include file /workspace/…`. Moving a clone has the same effect.
- Both routes record the platform in `build-info.txt`, and `asap7.lib` holds the absolute OSDI path. A check can compare both with the current machine and location.
- Nix links repair themselves: a link to a store path that does not exist on this machine dangles, and `env.sh` rebuilds.

### Template issues on macOS (main @ 77aa98a)

- **The macOS shell does not start.** The container runs `nix-shell` with no argument. Mounting the project at `/workspace` hides the `shell.nix` that was copied into the image, and the template keeps its own in `.flows/env/`. `nix-shell` therefore exits with "no 'shell.nix' or 'default.nix' file found". `nix-shell .flows/env/shell.nix`, as the Linux route runs it, works.
- **The container has no fontconfig configuration.** Xschem prints `Fontconfig error: Cannot load default config file` on every start. Netlisting is unaffected, but a test that treats any "error" line as a failure reports false failures.
- **First-time setup cannot run.** The macOS script builds the image before the steps that install and start Docker, and it stops at the first error (`set -e`). On a Mac without Docker, or with Docker Desktop not running, it never reaches those steps. This was found by reading the script.
- **The GUI needs an XQuartz setting.** The container shows the GUI on XQuartz over TCP (`DISPLAY=<ip>:0`). That needs XQuartz's "Allow connections from network clients" setting (`nolisten_tcp`), which is off by default. The GUI was not tested.
- **nixpkgs is fetched by branch name** (`nixos-25.11`), and so is EDA-Packaged's flake. The image holds the environment of the day it was built, and Docker's cache does not rebuild that layer when the branch moves. A container started after the branch moves would download the changed packages again, and lose them on exit. This follows from the setup and was not observed.
- **Smaller points:**
  - The macOS script ignores the analog/digital/mixed argument.
  - It runs `docker build` on every start (about a second when cached).
  - The template's Docker script for Linux points to `/nix-env/shell.nix`, which the image does not contain. Nothing calls that script.
  - The Dockerfile sets `NIX_CONFIG` twice, so the second value replaces the first (`sandbox = false`). This is harmless, because the base image's `nix.conf` already disables the sandbox.
- **Fixes, tested on Apple Silicon (2026-11-28; in the template's main branch since a70e406):**
  - **The macOS script runs `nix-shell .flows/env/shell.nix` with the type argument,** as the Linux route does. The template's own `./env.sh` then starts the container shell, in about 45 s with a built image. A type argument reaches it: `analog` gives an analog-only shell.
  - **The image is built after the setup steps.** With Docker absent, setup now reaches its Docker installation step.
  - **A fontconfig file generated from the shell's own fonts** (`makeFontsConf`), used only where `/etc/fonts/fonts.conf` is missing. Xschem's message disappears, and fontconfig finds the shell's fonts.
  - **Image rebuilds:** any change to the template's `.nix` files rebuilds the macOS image from scratch on its next start. The environment is built in a single image layer after those files are copied in, so that layer cannot be reused.


## 14. Leakage accuracy (MOD-1)

Question: is BSIM-CMG 111, which OSNAP7 uses, the reason the off-currents differ from the paper, given that the ASAP7 cards were made for BSIM-CMG 107? Measured 2026-12-31 on x86-64 Linux with ngspice 45 and Xyce 7.10.0, TT, 25 °C, `l=20n`, per fin. `scripts/cmg107_check.py` repeats the comparison in a few seconds.

### Findings

1. **BSIM-CMG 107 reproduces the paper.** Idsat, Ieff, Ioff, Vtsat and Vtlin of all eight devices (40 values) equal Tables 3 and 4 at their printed precision, except one Ieff that differs by 0.01 µA. This holds at `l=20n` but not at the card default of 21 nm, so the paper used 20 nm as well.
2. **The newer version causes the low channel leakage.** It is 0.54–0.56× the 107 value for NMOS and 0.79–0.83× for PMOS.
3. **Gate-induced drain leakage (GIDL) does not depend on the version.** It is identical in 107 and 111. The paper's NMOS Ioff matches the 107 current only without GIDL.
4. **The cause of finding 2 is the description of the fin,** which changed between BSIM-CMG 108 and 110.

### Method

- **BSIM-CMG 107 in Xyce.** Xyce has 107.0.0 built in (MOSFET level 107), as well as 108, 110 and 111.2.1. It runs the original HSPICE cards; only `level` and `version` change. nixpkgs' Xyce is prebuilt on cache.nixos.org (`nix/xyce.nix`).
- **The simulator is not a factor.** Xyce's 111.2.1 and ngspice's 111.0.0 give the same off-currents at every terminal, to about 0.1 fA, once two differences are removed:
  - Xyce's 111.2.1 has no `XL` parameter, so the cards' 1 nm has to be added to `l`.
  - It adds `gmin` (10⁻¹² S by default) between drain and body, which is 0.7 pA at 0.7 V.
- **Read small currents at 0 V terminals.** At the 0.7 V drain, rounding in ngspice is up to 0.2 pA, and tighter tolerances don't reduce it. The NMOS off-current is therefore the sum of the source, gate and body currents. `scripts/paper_check.py` does this too since MOD-1; it used to report 5.1 pA for SRAM NMOS instead of 4.9 pA.

### NMOS off-current by terminal (pA per fin)

| Device | Version | Source (channel) | Gate | Body (GIDL) | Drain (sum) | Paper |
|---|---|---|---|---|---|---|
| SRAM | 107 | 0.77 | 0.13 | 4.06 | 4.96 | 1 |
| | 111 | 0.42 | 0.45 | 4.06 | 4.93 | |
| RVT | 107 | 19.05 | 0.13 | 6.04 | 25.22 | 19 |
| | 111 | 10.25 | 0.34 | 6.04 | 16.63 | |
| LVT | 107 | 242.03 | 0.13 | 5.43 | 247.58 | 242 |
| | 111 | 132.74 | 0.27 | 5.43 | 138.44 | |
| SLVT | 107 | 2443.86 | 0.13 | 4.86 | 2448.85 | 2444 |
| | 111 | 1367.80 | 0.22 | 4.86 | 1372.88 | |

PMOS drain current, 107 / 111 / paper: SRAM 4.14 / 3.45 / 4, RVT 22.60 / 17.92 / 23, LVT 230.4 / 182.7 / 230, SLVT 2410 / 1919 / 2410. PMOS GIDL is negligible with these cards.

### GIDL

- The equation is the same in both sources, and so are the defaults the cards leave unset (`CGIDL` 0.5, `PGIDL` 1). Worked out by hand it gives 4.062 pA for SRAM NMOS, as both simulators do.
- With GIDL, the 107 drain current rounds to 0.005, 0.025, 0.248 and 2.449 nA. The paper lists 0.001, 0.019, 0.242 and 2.444 nA, which matches the source current alone (with or without the 0.13 pA of gate current).
- **What the paper did is an inference.** It used HSPICE, which was not available here. It may have measured the source current, or HSPICE may have treated GIDL differently.
- The 4–6 pA are what the published cards specify, so OSNAP7 keeps them. In circuits they matter mostly for SRAM NMOS.

### Fin description

- **107 uses the fin thickness,** `TFIN` = 6.5 nm. **110 and later use 2 × area / perimeter,** here 2 × 208 nm² / 70.5 nm = 5.9 nm.
- That length enters the short-channel scaling length (3.85 nm in 107, 3.65 nm in 111), the quantum-mechanical threshold shift and the channel charge.
- NMOS changes more than PMOS because the cards scale the quantum-mechanical shift by `qmfactor` = 2.5 for NMOS and 0 for PMOS.
- **Test:** 111 can take the fin from parameters: `GEOMOD=4` with `W_UFCM`, `CINS_UFCM` and `ACH_UFCM`, and `THETASCE`, `THETASW` and `THETADIBL` for the scaling length. With 107's values, 111 matches the 107 channel leakage within 0.7% and Vtsat within 0.3 mV on all eight devices. Setting only the scaling length closes about a sixth of the gap for NMOS and half for PMOS.
- Drive current recovers only partly: it stays 1–3% below 107. That part was not traced.

### Subthreshold swing and DIBL

BSIM-CMG 107 does not reproduce the paper's values for these two with the definitions in `scripts/paper_check.py`: swing is 1–6% below the paper and DIBL about 30% above it. Since everything else matches, the paper probably defines them differently. The differences from the paper therefore say little about the models. Compared with 107, 111 is within 1% for swing and 7–10% low for DIBL.

### Outcome

The models are unchanged; only the documentation and the checks are new. The parameters used in the fin test could correct the leakage without going back to BSIM-CMG 107. Only DC behaviour was tested with them, not capacitance, speed or the FF and SS corners.
