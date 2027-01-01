# Passive components for ASAP7 (MOD-2)

Where OSNAP7's metal resistors (`res_m1` to `res_m9`) and MOM capacitor (`cap_mom`) get their numbers, how good those numbers are, and what was left out. Written 2026-12-31. How to use the devices is in the [README](../README.md#resistors-and-capacitors).

**These are estimates from published ASAP7 dimensions, not foundry data.** ASAP7 itself has no resistors or capacitors: the layer table of its design rule manual has M1 to M9, the vias and a pad layer, and nothing else to build them from.

`python3 scripts/passives_check.py` repeats every comparison below in a few seconds.

## 1. Results

| Layers | Min. width / thickness (nm) | Resistance at min. width | Sheet resistance at min. width | Temperature coefficient | MOM density per layer |
|---|---|---|---|---|---|
| M1–M3 | 18 / 36 | 66.6 Ω/µm | 1.20 Ω/□ | 0.15 %/K | 2.47 fF/µm² |
| M4–M5 | 24 / 48 | 31.8 Ω/µm | 0.76 Ω/□ | 0.18 %/K | 1.85 fF/µm² |
| M6–M7 | 32 / 64 | 15.5 Ω/µm | 0.50 Ω/□ | 0.21 %/K | 1.39 fF/µm² |
| M8–M9 | 40 / 80 | 9.0 Ω/µm | 0.36 Ω/□ | 0.23 %/K | 1.11 fF/µm² |

- **Default MOM stack (M4 to M7):** 6.47 fF/µm², plus 0.09 fF/µm² to the substrate. All nine layers together give 16.1 fF/µm².
- **How far to trust them:** the resistance could be about 2× too high on M1–M3 if OpenROAD's numbers are the right ones (section 3). The capacitance agrees with OpenROAD within about 13% on every layer compared.

## 2. Sources

| Quantity | Source |
|---|---|
| Widths and pitches | ASAP7 paper, Table 1, and the design rule manual ([asap7_pdk_r1p7](https://github.com/The-OpenROAD-Project/asap7_pdk_r1p7), `docs/`). Minimum spacing equals minimum width on every layer. |
| Thicknesses, dielectric between layers | V. Vashishtha, [*Predictive Process Design Kits for the 7 nm and 5 nm Technology Nodes*](https://d1rbsgppyrdqq4.cloudfront.net/s3fs-public/c7/220511/Vashishtha_asu_0010E_19583.pdf), Arizona State University, 2019, section 3.2 and Table 3.1. The author is one of ASAP7's. The dielectric between two layers is as thick as the lower one. |
| Resistivities, via resistances | M. Zabihi et al., [arXiv 2106.08402](https://arxiv.org/abs/2106.08402), Tables V and VI. |
| Comparison values | [OpenROAD-flow-scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts), `flow/platforms/asap7/setRC.tcl` and `rcx_patterns.rules`. The check script downloads them at pinned commits; OSNAP7 does not store them. |

**The resistivities are second-hand.** The arXiv paper cites Clark et al., *Microelectronics Journal* 2016 and MSE 2017 ([DOI 10.1109/MSE.2017.7945071](https://doi.org/10.1109/MSE.2017.7945071)). The first does not contain them and the second could not be opened. Two things support them:
- The via resistances from the same paper (17, 12, 8 and 6 Ω) match OpenROAD's (17.2, 11.8, 8.2 and 6.3 Ω).
- They follow the size dependence expected of copper and extrapolate to its bulk value (section 3).

## 3. Resistors

**Formula:** ρ = 17.0 + 314 · (1/w + 1/t), in Ω·nm with width w and thickness t in nm. Then R = ρ · l / (w · t).

- The first term is bulk copper. The second is scattering at the wire's surfaces and grain boundaries, plus the area lost to the barrier. The thesis describes the same dependence.
- Both constants are fitted to the four published resistivities (43.2, 36.9, 32.0 and 28.8 Ω·nm), which they reproduce within 1%.
- **Wide wires are an extrapolation.** The published values are all at minimum width. A 10× wider M1 comes out at 0.76 Ω/□ instead of 1.20.

**Temperature:** only the bulk term changes, by 0.39 %/K. Narrow wires therefore change less than wide ones. Values are for 25 °C. Thermal noise is included.

**Against OpenROAD** (Ω/µm at minimum width):

| Layer | OSNAP7 | `setRC.tcl` | Ratio |
|---|---|---|---|
| M1 | 66.6 | 70.4 | 1.06 |
| M2, M3 | 66.6 | 29.7, 31.3 | 0.45, 0.47 |
| M4, M5 | 31.8 | 18.0, 19.0 | 0.57, 0.60 |
| M6, M7 | 15.5 | 11.9, 12.5 | 0.77, 0.81 |
| M8, M9 | 9.0 | 8.4, 8.9 | 0.94, 0.99 |

OpenROAD's M2 and M3 values imply about 20 Ω·nm, close to bulk copper, which is not realistic for an 18 nm wire. OSNAP7 therefore uses the published resistivities. OpenROAD's M1 value is not a like-for-like comparison: `setRC.tcl` has 70.4 Ω/µm, but its extraction rules have 31.3.

## 4. MOM capacitor

**Structure assumed:** every layer from `bot` to `top` is filled with minimum-width, minimum-spacing fingers, alternately P and M. The fingers run along `l` on odd layers and along `w` on even ones, ASAP7's routing directions.

**Capacitance between neighbouring fingers:** 2.57 · k · ε₀ per length, 0.0887 fF/µm with k = 3.9.
- **The 2.57 is a two-dimensional field solution.** One number covers all layers because all have the same proportions: spacing equal to width, thickness twice the width, and the next layer one thickness away. The solution converges to 2.573. The neighbouring layers are treated as grounded planes, and only the finger-to-finger part is counted.
- **k = 3.9 is chosen, not published.** ASAP7 gives no dielectric constant. With 3.9 the result is centred on OpenROAD's extraction rules, whose layers individually correspond to k between 3.5 and 4.4:

| Layer | M2 | M3 | M4 | M5 | M6 | M7 | M8 | M9 |
|---|---|---|---|---|---|---|---|---|
| OpenROAD / OSNAP7 | 0.92 | 0.92 | 1.05 | 1.07 | 0.90 | 1.05 | 1.03 | 1.13 |

M6 and M7 are interpolated: OpenROAD's tables list 24 and 48 nm spacing for them, not their minimum of 32 nm.

**Series resistance:** the current falls linearly along each finger, which gives 4/3 × (resistance of one finger) / (number of fingers) per layer. The layers act in parallel. A 1 µm × 1 µm M4–M7 capacitor has 0.45 Ω. Longer fingers have more: the value grows with the finger length over the width across the fingers.

**Capacitance to the substrate:** a parallel plate below the lowest layer, half of it at each terminal. It needs the height of M1, which no source gives. **150 nm is assumed.** It hardly matters from M4 up (1.5% of the default stack's capacitance), but does for `bot=1` (0.23 fF/µm²).

## 5. Limits

- **No corners or mismatch.** ASAP7 publishes no metal variation, so the values are the same in tt, ff and ss.
- **Resistors have no parasitics:** no capacitance to neighbours or the substrate, and no end vias. Per via, add about 17 Ω (V1–V3), 12 Ω (V4–V5), 8 Ω (V6–V7) or 6 Ω (V8).
- **Resistors are long.** 1 kΩ takes 15 µm of minimum-width M1.
- **The MOM density is for ideal fingers.** Finger ends, vias and terminal straps are left out, and so is coupling between layers. That coupling adds capacitance, by a rough estimate 5–10%.
- **Widths are not checked.** A width below the layer's minimum gives a result without a warning.
- **`bot` must not exceed `top`.** ngspice then stops with an "unknown parameter" error.

## 6. Considered and left out

- **MIM capacitor.** Real processes often have one, but ASAP7 has no MIM layer. Its density and design rules would be invented.
- **High-resistance film or polysilicon resistor.** No such layer in ASAP7 either.
- **MOS capacitor symbols.** These would only be the existing transistors with drain and source tied together, which a schematic can do directly. As a guide, an RVT device at `l=20n` has about 66 aF per fin at 0.7 V and 23 aF when off. The models have no gate resistance, so their Q is optimistic.
- **Varactor (accumulation mode), diode, bipolar transistor.** ASAP7 has no models for them.
- **Inductor.** The thickest metal is 80 nm, which makes its resistance too high for a useful one.
- **OpenROAD's resistances:** see section 3.
- **The encrypted extraction file** in ASAP7's standard-cell repository (`qrcTechFile_typ03_*`). It was not opened.

## 7. Implementation notes

- **`models/passives.py` writes `passives.spice`** into the model folder and includes it from every section of `asap7.lib`. The usual `.lib` line therefore loads the passives too.
- **It is separate from `models/asap7_models.py`** because `build.py` accepts a prebuilt package only with the exact `asap7_models.py` it was built with. For the same reason `passives.spice` is not in the packages, but written at install time.
- **`nix/models.nix` has two steps.** `bsimcmg.osdi` contains its own Nix store path, so any change to the step that compiles it changes the file and every release package. The passives are added in a second step, and the x86-64 Linux package stays identical to v0.2.1's.
- **The reference values in `scripts/verify.sh`** were worked out by hand from the formulas above, not copied from ngspice.
