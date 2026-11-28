# Issues & Decisions

## User decisions

| ID | Date | Decision |
|----|------|----------|
| D1 | 2026-11-27 | OSNAP7 is self-contained. No changes to TinyTapeout_Flows (UW-ASIC's repo) or to EDA-Packaged. |
| D2 | 2026-11-27 | The AVX-512 crash (I1) is handled inside OSNAP7 by compiling our own `bsimcmg.osdi` with `--target_cpu generic`. The user leaned this way and Claude recommended the same. This project makes no upstream change. |
| D3 | 2026-11-27 | "Usable in simulation" is verified as Xschem netlist → ngspice-45 directly, not through the template's `make sim` (see I3). |
| D4 | 2026-11-27 | Scope: everything needed for schematic work. Standard-cell symbols are deferred; they are optional for schematics and can be added later as a separate library. The sky130 Xschem symbols may be adapted for ASAP7. |
| D5 | 2026-11-27 | `plan.md` approved. |
| D6 | 2026-11-27 | No optional extras for now: no 3-terminal symbol variants and no operating-point annotation (gm/Id/Vth shown on the symbols after a simulation). |
| D7 | 2026-11-27 | OSNAP7's own license is deferred. No LICENSE file yet. The adapted sky130 drawings keep their Apache-2.0 notice in every generated symbol regardless. |

## Issues

### I1: The cached ASAP7 OSDI requires AVX-512 (handled by D2)
The omarsiwy-cachix build of `models/osdi/bsimcmg.osdi` contains 461 AVX-512 (zmm) instructions. openvaf-r compiles for the build machine's CPU by default. On CPUs without AVX-512 (for example the user's Ryzen 5 7520U, Zen 2) ngspice stops with "illegal instruction". Upstream EDA-Packaged `nix/asap7.nix` (HEAD 13c09bb, 2026-11-27) still compiles without `--target_cpu generic`.

### I2: The template has no ASAP7 and is hardwired to sky130 (handled by D1)
The template imports EDA-Packaged (which exports `asap7`), but nothing on template `main` (77aa98a) uses it. `.flows/env/shell.nix` exports `PDK=sky130A` and runs `volare enable --pdk sky130`. The schematic `xschemrc` reads `$PDK_ROOT`/`$PDK` from the environment (default sky130A) and sources `$PDK_ROOT/$PDK/libs.tech/xschem/xschemrc`. OSNAP7 therefore has to plug in from outside the template.

### I3: The template's `make sim` cannot run (handled by D3)
`make sim` runs SpiceRack Python testbenches. Upstream EDA-Packaged has SpiceRack and cktImg commented out ("repo currently unavailable"), so they are missing from the shell.

### I4: ASAP7 cards have no flicker-noise parameters (documented, not fixable here)
The ASAP7 model cards set no flicker-noise parameters. In a common-source test, noise analysis works: the output noise is 503 nV/√Hz at 1 kHz and 20 nV/√Hz at 100 MHz. The 1/f part, however, comes from BSIM-CMG's built-in defaults, not ASAP7 data, so treat low-frequency noise results as rough. To be stated in the README.

### I5: OpenVAF limitations (no effect on BSIM-CMG; matters for behavioural Verilog-A)
From the openvaf-r source:
- **Rejected with an error:** `transition`, `slew`, `laplace_*`, `zi_*`, `last_crossing`, file I/O, random functions, and digital nets.
- **Silently ignored:** event controls other than `initial_step`/`final_step` (for example `@(cross)` and `@(timer)`). Their body runs on every evaluation.
- **Output is CPU-specific by default** (I1, solved with `--target_cpu generic`).
- **Reports success even when its link step fails.** `nix/models.nix` checks that the output file exists.

BSIM-CMG itself compiles and simulates correctly in DC, transient, AC, noise and operating point.

### I6: The models need ngspice 44 or newer (handled: warning, check and docs)
- openvaf-r writes OSDI 0.4 models, which ngspice loads from version 44 on.
- The system `/usr/bin/ngspice` (ngspice-42) rejects them ("only supports OSDI v0.3"). It also doesn't expand `$ASAP7_MODELS` in `.lib` paths.
- The template shell provides ngspice-45, so normal use is fine.
- `env.sh` warns when an older ngspice is first on PATH, `scripts/verify.sh` refuses to run with one, and the README states the requirement.

### I7: Symbols did not pass ASAP7's fixed gate length (fixed 2026-11-27)
I checked the names against ASAP7's own sources: the HSPICE cards, the Cadence device cells in `cdslib/asap7_TechLib`, the DRM and the paper. These match:
- the 8 model and cell names (`nmos`/`pmos` × `slvt`/`lvt`/`rvt`/`sram`);
- the pin order (D G S B);
- the size parameter (`nfin`, default 1);
- the corner names (TT/FF/SS) and the Vt flavour names.

**One mismatch:** the Cadence cells netlist every transistor with a fixed, non-editable `l=20n`, the drawn gate width of DRM rule GATE.W.1. Our symbols passed no `l`, so BSIM-CMG used the card default of 21 nm. That gave 1.3–2.6% less drive current and 7–12% less leakage.

**Fixed:** the symbols, the reference decks and the `asap7.lib` header now use `l=20n`, and the verify.sh reference values were re-measured.

**Remaining differences, by design:**
- Instance prefix `N`, which ngspice requires for OSDI devices (ASAP7's CDL uses `M`).
- No `w` parameter. Cadence computes w = nfin × 27 nm for netlisting, but it is not a BSIM-CMG parameter.
- Extra `nf` and `mult`.

### Environment change: ngspice-45 in the user's Nix profile (2026-11-27, user request)
- Installed with `nix profile install nixpkgs#ngspice`, giving `~/.nix-profile/bin/ngspice`. That is ngspice-45, the same version as the template shell.
- `~/.nix-profile/bin` comes before `/usr/bin` on PATH, so the apt ngspice-42 is shadowed, not removed.
- To undo: `nix profile remove ngspice`.
- Upstream's newest release is 47; nixpkgs packages 45.

## Verification (2026-11-27)

Checked against step 4 of instructions.md, using xschem 3.4.7 and ngspice-45.

**Structure.** Every planned file exists and is used:
- `nix/models.nix`, `env.sh`, `.gitignore`;
- `scripts/gen_symbols.py`, `scripts/verify.sh`, `scripts/decks/{idsat,inv,ringosc}.sp`;
- `pdk/asap7/libs.tech/xschem/{xschemrc, asap7/*.sym (8 devices + corner), asap7_tests/*}`;
- `README.md`.

Deliberately absent: LICENSE (D7) and the optional extras (D6).

**Correctness.** `scripts/verify.sh`: 37/37 checks pass (38/38 after I9 added the raw-file check).
- The OSDI has 0 AVX-512 instructions.
- The hand-written decks match the research values within 1% (Idsat of all 8 devices, inverter tpHL/tpLH, ring oscillator at tt/ff/ss).
- Every Xschem netlist gives the same results as its deck, digit for digit, at tt, ff and ss.
- Corner ordering is FF > TT > SS.

**Function in Xschem and simulation.**
- A block built from the unmodified template schematic files passes `make update-pdk` with `PDK=asap7`.
- Xschem, loading the template xschemrc exactly as `make schematic` does, netlists all four testbenches, and ngspice simulates them.
- Standalone Xschem (started in `pdk/asap7/libs.tech/xschem/`) also works.
- `env.sh` was tested sourced, executed, without xschem on PATH, and with ngspice-42 first on PATH.
- SVG renders of every testbench and symbol were checked by eye.

**Not done by Claude: an interactive GUI session.** It has to be done by hand:
1. In the template shell, `source OSNAP7/env.sh`, then `make schematic` in a block.
2. Place `asap7/nmos_rvt.sym` with Shift+I, and add `asap7/corner.sym`.
3. Open `asap7_tests/test_inv.sch` and press Simulate. ngspice should print tphl ≈ 7.29 ps and tplh ≈ 8.38 ps and open a plot window.

### I8: Two corner blocks silently use the first (documented)
If a netlist loads `asap7.lib` twice (two corner blocks, or tt and then ff), ngspice reports no error and keeps the **first** corner. Loading `bsimcmg.osdi` twice is harmless. The README says to use exactly one corner block.

### I9: Batch simulation wrote no waveform file (fixed)
ngspice ignores `-r <file>.raw` when a netlist has its own `.control` block, so Xschem's batch Simulate mode and its waveform viewer got nothing. Each testbench now ends its analysis with `write <name>.raw`, which lands in the netlist folder where Xschem looks for it. verify.sh now runs its simulations in the netlist folder (as Xschem does) and checks that `test_inv.raw` is written.

## Additional checks (2026-11-27, after review)

| Check | Result |
|---|---|
| Names against ASAP7's own sources | Match, with one fix: `l=20n` (I7) |
| `scripts/verify.sh`, xschem 3.4.7 + the profile ngspice-45 | 38/38 pass |
| `scripts/verify.sh`, older xschem (banner V3.4.4; nixpkgs labels it 3.4.6) | 38/38 pass |
| Fresh copy of the repo: `source env.sh`, then `verify.sh` | 38/38 pass (models linked from the Nix cache) |
| Xschem's three default ngspice commands (`-i … -a`, `… -a`, `-b -r …`) | All give the same delays; `-b -r` wrote no raw file, fixed (I9) |
| Models loaded twice | No error; the first corner wins (I8) |
| Garbage collection (`nix-store --gc --print-dead`) | The current models and the ASAP7 card package are not collectable; only the superseded build is |
| Corners, all 8 devices | FF > TT > SS everywhere; SLVT > LVT > RVT > SRAM in every corner |
| Temperature (RVT, −40 / 25 / 125 °C) | Idsat 38.0 / 35.9 / 33.8 µA (NMOS); Ioff 6.4 / 16.5 / 540 pA; PMOS likewise |
| `scripts/paper_check.py` against the paper's Tables 3 and 4 | See below |

**Against the ASAP7 paper** (TT, 25 °C, per fin; Vt at 10 nA/fin, the criterion the paper's own numbers imply):

| Parameter | NMOS | PMOS |
|---|---|---|
| Idsat | −3% to −7% | −2% to −3.5% |
| Ieff | −5% to −7% | −3% |
| Vtsat, Vtlin | +11 to +17 mV | −1 to +7 mV |
| Subthreshold swing | −2% | −5% to −6% |
| DIBL | about +19% | about +21% |
| Ioff (RVT/LVT/SLVT) | −13% to −44% | −14% to −22% |
| Ioff (SRAM) | +412% | −14% |

- The lower NMOS Ioff follows from its 13–16 mV higher Vt.
- The SRAM NMOS Ioff of 5.1 pA is mostly GIDL (4.1 pA). BSIM-CMG 111 adds about 4–6 pA of GIDL per fin to every flavour, which the paper's 1 pA evidently does not include.

**Conclusion:** drive currents and thresholds are good to a few percent and a few mV; treat leakage as rough. The likely cause is that the BSIM-CMG 107 cards run on the BSIM-CMG 111 model. It can't be checked further without HSPICE.
