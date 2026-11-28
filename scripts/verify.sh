#!/usr/bin/env bash
# OSNAP7 headless verification.
#
#   ./env.sh                       (in your TinyTapeout_Flows project: puts xschem/ngspice on PATH)
#   source /path/to/OSNAP7/env.sh   (builds the models)
#   /path/to/OSNAP7/scripts/verify.sh [--render]
#
# Checks
#   1. Models: asap7.lib and bsimcmg.osdi exist, and the OSDI has no AVX-512 instructions.
#   2. The hand-written decks in scripts/decks give the reference values below (model drift).
#   3. Template integration: a throwaway block made from the template's own schematic files
#      (read from the TinyTapeout_Flows clone's main branch; the clone is not modified)
#      passes `make update-pdk` and netlists every asap7_tests testbench, loading the
#      template xschemrc exactly as `make schematic` does.
#   4. Each Xschem netlist simulates and matches its hand-written deck (symbols, corner
#      block and netlisting are right).
#   5. Ring oscillator: ff faster than tt faster than ss, for both deck and Xschem netlist.
#   --render: SVG of every testbench and symbol in build/verify/img (plus PNG when
#   inkscape is available) for a visual check.
#
# Environment: TT_FLOWS, a TinyTapeout_Flows clone to test against; if unset, the template is
# cloned from GitHub into build/TinyTapeout_Flows on first use (needs network once).
# XSCHEM, NGSPICE, INKSCAPE (default: from PATH).
set -uo pipefail

OSNAP7="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TT_FLOWS="${TT_FLOWS:-}"
XSCHEM="${XSCHEM:-xschem}"
NGSPICE="${NGSPICE:-ngspice}"
INKSCAPE="${INKSCAPE:-inkscape}"
RENDER=0
[ "${1:-}" = "--render" ] && RENDER=1

# Test this checkout, whatever the calling shell had selected.
export PDK_ROOT="$OSNAP7/pdk" PDK=asap7
export ASAP7_MODELS="$OSNAP7/pdk/asap7/libs.tech/ngspice"
TESTS="$OSNAP7/pdk/asap7/libs.tech/xschem/asap7_tests"
DECKS="$OSNAP7/scripts/decks"
OUT="$OSNAP7/build/verify"
rm -rf "$OUT"
mkdir -p "$OUT/netlist" "$OUT/log"

# Reference values: hand-written decks, TT, 25 C, l=20n (ASAP7's fixed gate length),
# generic OSDI, ngspice-45. l=20n because ASAP7's own device cells fix it there.
declare -A REF=(
  [n_slvt]=49.12 [n_lvt]=43.34 [n_rvt]=35.87 [n_sram]=26.52
  [p_slvt]=44.75 [p_lvt]=38.92 [p_rvt]=31.86 [p_sram]=25.97
  [tphl]=7.290e-12 [tplh]=8.378e-12
  [f_tt]=34.22 [f_ff]=38.76 [f_ss]=29.64
)
REF_TOL=0.01     # decks against the reference values
MATCH_TOL=0.001  # Xschem netlists against the decks (same circuit, so identical)

pass=0 fail=0
ok()  { printf '  PASS  %s\n' "$*"; pass=$((pass + 1)); }
bad() { printf '  FAIL  %s\n' "$*"; fail=$((fail + 1)); }
# value NAME FILE: the number in an ngspice "NAME = value" line (print or meas output)
value() { awk -v n="$1" '$1 == n && $2 == "=" { print $3; exit }' "$2"; }
# near A B TOL: |A - B| <= TOL * |B|
near() { awk -v a="$1" -v b="$2" -v t="$3" \
  'BEGIN { if (a == "" || b == "") exit 1; d = a - b; if (d < 0) d = -d; m = b < 0 ? -b : b; exit !(d <= t * m) }'; }
compare() { # LABEL GOT EXPECTED TOL
  if near "$2" "$3" "$4"; then ok "$1: $2 (expected $3)"; else bad "$1: got '${2}', expected $3 (tolerance $4)"; fi
}
sim() { # DECK LOG [CORNER]   (runs in the netlist folder, as Xschem's Simulate does)
  if [ -n "${3:-}" ]; then
    sed "s/\(asap7\.lib\"\) tt\$/\1 $3/" "$1" > "$2.sp"
    ( cd "$OUT/netlist" && "$NGSPICE" -b "$2.sp" > "$2" 2>&1 )
  else
    ( cd "$OUT/netlist" && "$NGSPICE" -b "$1" > "$2" 2>&1 )
  fi
}

echo "OSNAP7 verification ($OSNAP7)"
for tool in "$XSCHEM" "$NGSPICE"; do
  command -v "$tool" >/dev/null 2>&1 || { echo "error: $tool not found (enter the template shell first)" >&2; exit 2; }
done
NGV="$("$NGSPICE" -v 2>/dev/null | sed -n 's/.*ngspice-\([0-9][0-9]*\).*/\1/p' | head -n 1)"
if [ -z "$NGV" ] || [ "$NGV" -lt 44 ]; then
  echo "error: $NGSPICE is ngspice-${NGV:-unknown}; the ASAP7 models (OSDI 0.4) need ngspice 44 or newer" >&2
  exit 2
fi
echo "tools: $("$XSCHEM" -v 2>&1 | head -n 1), ngspice-$NGV"

echo "1. Models"
if [ -f "$ASAP7_MODELS/asap7.lib" ] && [ -f "$ASAP7_MODELS/bsimcmg.osdi" ]; then
  ok "models present: $(readlink -f "$ASAP7_MODELS")"
else
  bad "no models at $ASAP7_MODELS (run: source $OSNAP7/env.sh)"; echo "$pass passed, $fail failed"; exit 1
fi
if [ "$(uname -m)" = x86_64 ] && command -v objdump >/dev/null 2>&1; then
  n=$(objdump -d "$ASAP7_MODELS/bsimcmg.osdi" | grep -c '%zmm')
  [ "$n" -eq 0 ] && ok "bsimcmg.osdi has no AVX-512 instructions" || bad "bsimcmg.osdi has $n AVX-512 instructions"
else
  echo "  SKIP  AVX-512 check (needs x86_64 and objdump)"
fi

echo "2. Hand-written decks against reference values"
sim "$DECKS/idsat.sp" "$OUT/log/deck_idsat"
for k in n_slvt n_lvt n_rvt n_sram p_slvt p_lvt p_rvt p_sram; do
  compare "deck idsat $k [uA/fin]" "$(value $k "$OUT/log/deck_idsat")" "${REF[$k]}" $REF_TOL
done
sim "$DECKS/inv.sp" "$OUT/log/deck_inv"
for k in tphl tplh; do compare "deck inverter $k [s]" "$(value $k "$OUT/log/deck_inv")" "${REF[$k]}" $REF_TOL; done
for c in tt ff ss; do
  sim "$DECKS/ringosc.sp" "$OUT/log/deck_ringosc_$c" $c
  compare "deck ring oscillator $c [GHz]" "$(value f_ghz "$OUT/log/deck_ringosc_$c")" "${REF[f_$c]}" $REF_TOL
done

echo "3. Template integration (TinyTapeout_Flows main, unmodified)"
BLK="$OUT/block"
if [ -z "$TT_FLOWS" ]; then
  TT_FLOWS="$OSNAP7/build/TinyTapeout_Flows"
  if [ ! -d "$TT_FLOWS/.git" ]; then
    echo "  fetching the template: git clone --depth 1 https://github.com/UW-ASIC/TinyTapeout_Flows"
    git clone --quiet --depth 1 --branch main https://github.com/UW-ASIC/TinyTapeout_Flows "$TT_FLOWS" ||
      { bad "could not clone the template (offline? set TT_FLOWS to a local clone)"; echo "$pass passed, $fail failed"; exit 1; }
  fi
fi
mkdir -p "$BLK/build/schematic" "$BLK/schematics" "$BLK/symbols"
if git -C "$TT_FLOWS" show main:.flows/analog/build/schematic/xschemrc > "$BLK/build/schematic/xschemrc" 2>/dev/null &&
   git -C "$TT_FLOWS" show main:.flows/analog/build/schematic/Makefile > "$BLK/build/schematic/Makefile" 2>/dev/null &&
   git -C "$TT_FLOWS" show main:.flows/analog/build/config.mk.template 2>/dev/null |
     sed -e 's/@BLOCK_NAME@/osnap7_check/g' -e 's/@BLOCK_DEPENDS@//g' > "$BLK/build/config.mk"; then
  ok "block created from $TT_FLOWS (main @ $(git -C "$TT_FLOWS" rev-parse --short main))"
else
  bad "could not read the template from $TT_FLOWS (set TT_FLOWS)"; echo "$pass passed, $fail failed"; exit 1
fi
# The Makefile refuses to run outside a nix shell; it only checks that the variable is set.
if IN_NIX_SHELL="${IN_NIX_SHELL:-impure}" make -s -C "$BLK/build/schematic" update-pdk > "$OUT/log/update-pdk" 2>&1; then
  ok "make update-pdk: $(grep -o 'PDK: .*' "$OUT/log/update-pdk")"
else
  bad "make update-pdk failed: $(tail -2 "$OUT/log/update-pdk")"
fi
TBS="test_nmos test_pmos test_inv test_ringosc"
for tb in $TBS; do
  ( cd "$BLK/build/schematic" &&
    "$XSCHEM" -n -s -q -x -r -o "$OUT/netlist" "$TESTS/$tb.sch" > "$OUT/log/xschem_$tb" 2>&1 )
  if [ -s "$OUT/netlist/$tb.spice" ] && ! grep -q -i -E 'not found|error' "$OUT/log/xschem_$tb"; then
    ok "netlisted $tb.sch ($(grep -c -E '^N' "$OUT/netlist/$tb.spice") N-prefix device lines)"
  else
    bad "netlisting $tb.sch: $(grep -i -E 'not found|error' "$OUT/log/xschem_$tb" | head -1)"
  fi
done
if grep -q -E '^\.lib ".*/asap7\.lib" tt$' "$OUT/netlist/test_inv.spice" 2>/dev/null; then
  ok "corner block writes the .lib line"
else
  bad "corner block: no '.lib \"…/asap7.lib\" tt' line in test_inv.spice"
fi

echo "4. Xschem netlists against the hand-written decks"
sim "$OUT/netlist/test_nmos.spice" "$OUT/log/tb_nmos"
sim "$OUT/netlist/test_pmos.spice" "$OUT/log/tb_pmos"
for f in slvt lvt rvt sram; do
  compare "test_nmos id_$f" "$(value id_$f "$OUT/log/tb_nmos")" "$(value n_$f "$OUT/log/deck_idsat")" $MATCH_TOL
  compare "test_pmos id_$f" "$(value id_$f "$OUT/log/tb_pmos")" "$(value p_$f "$OUT/log/deck_idsat")" $MATCH_TOL
done
sim "$OUT/netlist/test_inv.spice" "$OUT/log/tb_inv"
for k in tphl tplh; do
  compare "test_inv $k" "$(value $k "$OUT/log/tb_inv")" "$(value $k "$OUT/log/deck_inv")" $MATCH_TOL
done
if [ -s "$OUT/netlist/test_inv.raw" ]; then
  ok "test_inv wrote test_inv.raw next to its netlist (for Xschem's waveform viewer)"
else
  bad "test_inv did not write test_inv.raw next to its netlist"
fi
for c in tt ff ss; do
  sim "$OUT/netlist/test_ringosc.spice" "$OUT/log/tb_ringosc_$c" $c
  compare "test_ringosc $c f_ghz" "$(value f_ghz "$OUT/log/tb_ringosc_$c")" "$(value f_ghz "$OUT/log/deck_ringosc_$c")" $MATCH_TOL
done

echo "5. Corner ordering"
for src in deck tb; do
  ff=$(value f_ghz "$OUT/log/${src}_ringosc_ff"); tt=$(value f_ghz "$OUT/log/${src}_ringosc_tt"); ss=$(value f_ghz "$OUT/log/${src}_ringosc_ss")
  if awk -v a="$ff" -v b="$tt" -v c="$ss" 'BEGIN { exit !(a != "" && b != "" && c != "" && a > b && b > c) }'; then
    ok "$src ring oscillator: ff $ff > tt $tt > ss $ss GHz"
  else
    bad "$src ring oscillator ordering: ff '$ff' tt '$tt' ss '$ss'"
  fi
done

if [ $RENDER -eq 1 ]; then
  echo "6. Render (visual check)"
  mkdir -p "$OUT/img"
  for f in "$TESTS"/*.sch "$TESTS"/../asap7/*.sym; do
    name="$(basename "${f%.*}")"
    ( cd "$BLK/build/schematic" && "$XSCHEM" -q -x -r --svg --plotfile "$OUT/img/$name.svg" "$f" > /dev/null 2>&1 )
    if command -v "$INKSCAPE" >/dev/null 2>&1; then
      "$INKSCAPE" --export-type=png --export-width=1600 --export-filename="$OUT/img/$name.png" "$OUT/img/$name.svg" > /dev/null 2>&1
    fi
  done
  echo "  images in $OUT/img"
fi

echo "$pass passed, $fail failed (logs and netlists in $OUT)"
[ $fail -eq 0 ]
