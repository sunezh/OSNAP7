#!/usr/bin/env bash
# OSNAP7 headless verification.
#
#   source /path/to/OSNAP7/env.sh        (models ready; xschem and ngspice on PATH)
#   /path/to/OSNAP7/scripts/verify.sh [--no-template] [--no-xschem] [--render]
#
# Checks
#   1. Models: asap7.lib, bsimcmg.osdi and passives.spice exist (Nix build or models/build.py), env.sh
#      accepts them (models/build.py: installed for this machine and this location), and
#      the OSDI has no AVX-512 instructions.
#   2. The hand-written decks in scripts/decks give the reference values below (model drift).
#   3. Template integration: a throwaway block made from the template's own schematic files
#      (read from the TinyTapeout_Flows clone's main branch; the clone is not modified)
#      passes `make update-pdk` and netlists every asap7_tests testbench, loading the
#      template xschemrc exactly as `make schematic` does. Skipped with --no-template.
#   4. Standalone Xschem: a throwaway HOME whose own ~/.xschem/xschemrc sets a library path
#      and then sources OSNAP7's xschemrc, as a user without the template would. Every
#      testbench netlists with no PDK variables set, and the user's path survives.
#   5. Each Xschem netlist (template and standalone) simulates and matches its
#      hand-written deck: symbols, corner block and netlisting are right.
#   6. Corners: ring oscillator ff faster than tt faster than ss, for the decks and the
#      netlists; passives load in ff and ss too, with the same values as in tt.
#   7. With Nix: nix/pdk.nix, the tree TinyTapeout_Flows uses when a project selects ASAP7,
#      has the same models as check 1, and check 3's block netlists and simulates with it.
#   --no-xschem: checks 1, 2, 6 and 7 for the decks only, with ngspice alone (for machines
#   without Xschem, such as CI's macOS runners).
#   --render: SVG of every testbench and symbol in build/verify/img (plus PNG when
#   inkscape is available) for a visual check.
#
# Environment: TT_FLOWS, a TinyTapeout_Flows clone to test against; if unset, the template is
# cloned from GitHub into build/TinyTapeout_Flows on first use (needs network once).
# XSCHEM, NGSPICE, INKSCAPE (default: from PATH).
# ngspice runs with this script's own init file (one OpenMP thread), not ~/.spiceinit.
set -uo pipefail

OSNAP7="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TT_FLOWS="${TT_FLOWS:-}"
XSCHEM="${XSCHEM:-xschem}"
NGSPICE="${NGSPICE:-ngspice}"
INKSCAPE="${INKSCAPE:-inkscape}"
RENDER=0 TEMPLATE=1 WITH_XSCHEM=1
for arg in "$@"; do
  case "$arg" in
    --render) RENDER=1 ;;
    --no-template) TEMPLATE=0 ;;
    --no-xschem) WITH_XSCHEM=0 TEMPLATE=0 ;;
    *) echo "usage: $0 [--no-template] [--no-xschem] [--render]" >&2; exit 2 ;;
  esac
done
if [ $RENDER -eq 1 ] && [ $WITH_XSCHEM -eq 0 ]; then
  echo "error: --render needs Xschem, so it cannot be combined with --no-xschem" >&2; exit 2
fi

# Test this checkout, whatever the calling shell had selected.
export PDK_ROOT="$OSNAP7/pdk" PDK=asap7
export ASAP7_MODELS="$OSNAP7/pdk/asap7/libs.tech/ngspice"
XSCHEM_DIR="$OSNAP7/pdk/asap7/libs.tech/xschem"
TESTS="$XSCHEM_DIR/asap7_tests"
DECKS="$OSNAP7/scripts/decks"
OUT="$OSNAP7/build/verify"
rm -rf "$OUT"
mkdir -p "$OUT/log" "$OUT/spiceinit"
# ngspice reads one user init file after its own startup script: use this one, so that a
# personal ~/.spiceinit cannot change the results. One thread: builds with OpenMP (such as
# nixpkgs') start 8, and on every solver step they split the few OSDI devices of these
# small circuits over them. On macOS that is many times slower; the results are the same.
echo "set num_threads=1" > "$OUT/spiceinit/.spiceinit"
export SPICE_USERINIT_DIR="$OUT/spiceinit"

# Reference values: hand-written decks, TT, 25 C, l=20n (ASAP7's fixed gate length),
# generic OSDI, ngspice-45. l=20n because ASAP7's own device cells fix it there.
# A function rather than an associative array, which macOS's bash 3.2 does not have.
ref() {
  case "$1" in
    n_slvt) echo 49.12 ;; n_lvt) echo 43.34 ;; n_rvt) echo 35.87 ;; n_sram) echo 26.52 ;;
    p_slvt) echo 44.75 ;; p_lvt) echo 38.92 ;; p_rvt) echo 31.86 ;; p_sram) echo 25.97 ;;
    tphl) echo 7.290e-12 ;; tplh) echo 8.378e-12 ;;
    f_tt) echo 34.22 ;; f_ff) echo 38.76 ;; f_ss) echo 29.64 ;;
    # Passives: worked out by hand from the formulas in Research/passives.md.
    r_m1) echo 66.62 ;; r_m8) echo 6.784 ;; c_mom) echo 25.88 ;; c_sub) echo 0.1887 ;;
    f3db) echo 9.774e8 ;;
  esac
}
REF_TOL=0.01     # decks against the reference values
MATCH_TOL=0.001  # Xschem netlists against the decks (same circuit, so identical)
TBS="test_nmos test_pmos test_inv test_ringosc test_passives"
PASSIVES="r_m1 r_m8 c_mom c_sub f3db"   # results of passives.sp and test_passives.sch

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
sim() { # DIR DECK LOG [CORNER]   (ngspice runs in DIR, as Xschem's Simulate runs in the netlist folder)
  local deck="$2"
  if [ -n "${4:-}" ]; then
    sed "s/\(asap7\.lib\"\) tt\$/\1 $4/" "$2" > "$3.sp"
    deck="$3.sp"
  fi
  ( cd "$1" && "$NGSPICE" -b "$deck" > "$3" 2>&1 )
}
netlist_ok() { # NETLIST LOG LABEL
  # Any "not found" or "error" line fails, except Xschem's Fontconfig message on systems
  # without a fontconfig setup (the template's container on macOS): it does not affect netlists.
  local problem
  problem="$(grep -i -E 'not found|error' "$2" | grep -v '^Fontconfig error: ' | head -n 1)"
  if [ -s "$1" ] && [ -z "$problem" ]; then
    ok "$3 ($(grep -c -E '^N|^X.* (res_m[1-9]|cap_mom) ' "$1") ASAP7 device lines)"
  else
    bad "$3: ${problem:-no netlist written}"
  fi
}

echo "OSNAP7 verification ($OSNAP7)"
need() { command -v "$1" >/dev/null 2>&1 || { echo "error: $1 not found on PATH" >&2; exit 2; }; }
[ $WITH_XSCHEM -eq 0 ] || need "$XSCHEM"
need "$NGSPICE"
NGV="$("$NGSPICE" -v 2>/dev/null | sed -n 's/.*ngspice-\([0-9][0-9]*\).*/\1/p' | head -n 1)"
if [ -z "$NGV" ] || [ "$NGV" -lt 44 ]; then
  echo "error: $NGSPICE is ngspice-${NGV:-unknown}; the ASAP7 models (OSDI 0.4) need ngspice 44 or newer" >&2
  exit 2
fi
if [ $WITH_XSCHEM -eq 1 ]; then
  # The version line; Xschem's very first run prints a line about creating ~/.xschem first.
  echo "tools: $("$XSCHEM" -v 2>&1 | grep -m 1 -i '^xschem v' || "$XSCHEM" -v 2>&1 | head -n 1), ngspice-$NGV"
else
  echo "tools: ngspice-$NGV (no Xschem: --no-xschem)"
fi

echo "1. Models"
for f in asap7.lib bsimcmg.osdi passives.spice; do
  [ ! -f "$ASAP7_MODELS/$f" ] || continue
  bad "no $f in $ASAP7_MODELS (see the README: source env.sh, or python3 models/build.py)"
  echo "$pass passed, $fail failed"; exit 1
done
# env.sh's own check, so a folder installed for another platform or location (which only
# fails later, in ngspice) is reported with its fix. For a Nix link it also runs nix-build.
if ! envsh="$(bash -c 'source "$1"' verify.sh "$OSNAP7/env.sh" 2>&1)"; then
  bad "env.sh does not accept the models in $ASAP7_MODELS:"
  printf '%s\n' "$envsh" | grep -v '^OSNAP7: warning:' | sed 's/^/        /'
  echo "$pass passed, $fail failed"; exit 1
fi
if [ -L "$ASAP7_MODELS" ]; then route="Nix build $(readlink "$ASAP7_MODELS")"
else route="models/build.py: $(head -n 1 "$ASAP7_MODELS/build-info.txt" 2>/dev/null)"; fi
ok "models present and accepted by env.sh ($route)"
if [ "$(uname -m)" = x86_64 ] && command -v objdump >/dev/null 2>&1; then
  n=$(objdump -d "$ASAP7_MODELS/bsimcmg.osdi" | grep -c '%zmm')
  [ "$n" -eq 0 ] && ok "bsimcmg.osdi has no AVX-512 instructions" || bad "bsimcmg.osdi has $n AVX-512 instructions"
else
  echo "  SKIP  AVX-512 check (needs x86_64 and objdump)"
fi

echo "2. Hand-written decks against reference values"
sim "$OUT/log" "$DECKS/idsat.sp" "$OUT/log/deck_idsat"
for k in n_slvt n_lvt n_rvt n_sram p_slvt p_lvt p_rvt p_sram; do
  compare "deck idsat $k [uA/fin]" "$(value $k "$OUT/log/deck_idsat")" "$(ref $k)" $REF_TOL
done
sim "$OUT/log" "$DECKS/inv.sp" "$OUT/log/deck_inv"
for k in tphl tplh; do compare "deck inverter $k [s]" "$(value $k "$OUT/log/deck_inv")" "$(ref $k)" $REF_TOL; done
for c in tt ff ss; do
  sim "$OUT/log" "$DECKS/ringosc.sp" "$OUT/log/deck_ringosc_$c" $c
  compare "deck ring oscillator $c [GHz]" "$(value f_ghz "$OUT/log/deck_ringosc_$c")" "$(ref f_$c)" $REF_TOL
done
for c in tt ff ss; do sim "$OUT/log" "$DECKS/passives.sp" "$OUT/log/deck_passives_$c" $c; done
for k in $PASSIVES; do
  compare "deck passives $k" "$(value $k "$OUT/log/deck_passives_tt")" "$(ref $k)" $REF_TOL
done

SETS=""
if [ $TEMPLATE -eq 1 ]; then
  echo "3. Template integration (TinyTapeout_Flows main, unmodified)"
  BLK="$OUT/block"
  if [ -z "$TT_FLOWS" ]; then
    TT_FLOWS="$OSNAP7/build/TinyTapeout_Flows"
    if [ ! -d "$TT_FLOWS/.git" ]; then
      echo "  fetching the template: git clone --depth 1 https://github.com/UW-ASIC/TinyTapeout_Flows"
      git clone --quiet --depth 1 --branch main https://github.com/UW-ASIC/TinyTapeout_Flows "$TT_FLOWS" ||
        { bad "could not clone the template (offline? set TT_FLOWS, or use --no-template)"; echo "$pass passed, $fail failed"; exit 1; }
    fi
  fi
  mkdir -p "$BLK/build/schematic" "$BLK/schematics" "$BLK/symbols" "$OUT/netlist-template"
  if git -C "$TT_FLOWS" show main:.flows/analog/build/schematic/xschemrc > "$BLK/build/schematic/xschemrc" 2>/dev/null &&
     git -C "$TT_FLOWS" show main:.flows/analog/build/schematic/Makefile > "$BLK/build/schematic/Makefile" 2>/dev/null &&
     git -C "$TT_FLOWS" show main:.flows/analog/build/config.mk.template 2>/dev/null |
       sed -e 's/@BLOCK_NAME@/osnap7_check/g' -e 's/@BLOCK_DEPENDS@//g' > "$BLK/build/config.mk"; then
    ok "block created from $TT_FLOWS (main @ $(git -C "$TT_FLOWS" rev-parse --short main))"
  else
    bad "could not read the template from $TT_FLOWS (set TT_FLOWS, or use --no-template)"; echo "$pass passed, $fail failed"; exit 1
  fi
  # The Makefile refuses to run outside a nix shell; it only checks that the variable is set.
  if IN_NIX_SHELL="${IN_NIX_SHELL:-impure}" make -s -C "$BLK/build/schematic" update-pdk > "$OUT/log/update-pdk" 2>&1; then
    ok "make update-pdk: $(grep -o 'PDK: .*' "$OUT/log/update-pdk")"
  else
    bad "make update-pdk failed: $(tail -2 "$OUT/log/update-pdk")"
  fi
  for tb in $TBS; do
    ( cd "$BLK/build/schematic" &&
      "$XSCHEM" -n -s -q -x -r -o "$OUT/netlist-template" "$TESTS/$tb.sch" > "$OUT/log/xschem_template_$tb" 2>&1 )
    netlist_ok "$OUT/netlist-template/$tb.spice" "$OUT/log/xschem_template_$tb" "template: netlisted $tb.sch"
  done
  if grep -q -E '^\.lib ".*/asap7\.lib" tt$' "$OUT/netlist-template/test_inv.spice" 2>/dev/null; then
    ok "template: corner block writes the .lib line"
  else
    bad "template: no '.lib \"…/asap7.lib\" tt' line in test_inv.spice"
  fi
  SETS="template"
elif [ $WITH_XSCHEM -eq 0 ]; then
  echo "3. Template integration: skipped (--no-xschem)"
else
  echo "3. Template integration: skipped (--no-template)"
fi

SA="$OUT/standalone"
standalone_xschem() { ( cd "$SA/run" && env -u PDK -u PDK_ROOT -u ASAP7_MODELS HOME="$SA/home" "$XSCHEM" "$@" ); }
if [ $WITH_XSCHEM -eq 1 ]; then
  echo "4. Standalone Xschem (your own xschemrc sources OSNAP7's; no PDK variables)"
  mkdir -p "$SA/home/.xschem" "$SA/run" "$SA/my_symbols" "$OUT/netlist-standalone"
  cat > "$SA/home/.xschem/xschemrc" <<EOF
# A user's own setting, made before OSNAP7's file is sourced: it must survive.
append XSCHEM_LIBRARY_PATH :$SA/my_symbols
source $XSCHEM_DIR/xschemrc
puts stderr "OSNAP7-LIBRARY-PATH: \$XSCHEM_LIBRARY_PATH"
EOF
  for tb in $TBS; do
    standalone_xschem -n -s -q -x -r -o "$OUT/netlist-standalone" "$TESTS/$tb.sch" > "$OUT/log/xschem_standalone_$tb" 2>&1
    netlist_ok "$OUT/netlist-standalone/$tb.spice" "$OUT/log/xschem_standalone_$tb" "standalone: netlisted $tb.sch"
  done
  libpath="$(grep -m 1 '^OSNAP7-LIBRARY-PATH:' "$OUT/log/xschem_standalone_test_inv")"
  if [[ "$libpath" == *":$SA/my_symbols:"* && "$libpath" == *"xschem_library/devices"* && "$libpath" == *":$XSCHEM_DIR"* ]]; then
    ok "standalone: Xschem's default path and the user's own entry are kept, OSNAP7's directory is added"
  else
    bad "standalone: library path lost entries: ${libpath:-no path printed}"
  fi
  SETS="$SETS standalone"
else
  echo "4. Standalone Xschem: skipped (--no-xschem)"
fi

if [ $WITH_XSCHEM -eq 1 ]; then
  echo "5. Xschem netlists against the hand-written decks"
else
  echo "5. Xschem netlists against the hand-written decks: skipped (--no-xschem)"
fi
for set in $SETS; do
  dir="$OUT/netlist-$set"
  sim "$dir" "$dir/test_nmos.spice" "$OUT/log/${set}_nmos"
  sim "$dir" "$dir/test_pmos.spice" "$OUT/log/${set}_pmos"
  for f in slvt lvt rvt sram; do
    compare "$set test_nmos id_$f" "$(value id_$f "$OUT/log/${set}_nmos")" "$(value n_$f "$OUT/log/deck_idsat")" $MATCH_TOL
    compare "$set test_pmos id_$f" "$(value id_$f "$OUT/log/${set}_pmos")" "$(value p_$f "$OUT/log/deck_idsat")" $MATCH_TOL
  done
  sim "$dir" "$dir/test_inv.spice" "$OUT/log/${set}_inv"
  for k in tphl tplh; do
    compare "$set test_inv $k" "$(value $k "$OUT/log/${set}_inv")" "$(value $k "$OUT/log/deck_inv")" $MATCH_TOL
  done
  if [ -s "$dir/test_inv.raw" ]; then
    ok "$set test_inv wrote test_inv.raw next to its netlist (for Xschem's waveform viewer)"
  else
    bad "$set test_inv did not write test_inv.raw next to its netlist"
  fi
  for c in tt ff ss; do
    sim "$dir" "$dir/test_ringosc.spice" "$OUT/log/${set}_ringosc_$c" $c
    compare "$set test_ringosc $c f_ghz" "$(value f_ghz "$OUT/log/${set}_ringosc_$c")" "$(value f_ghz "$OUT/log/deck_ringosc_$c")" $MATCH_TOL
  done
  sim "$dir" "$dir/test_passives.spice" "$OUT/log/${set}_passives"
  for k in $PASSIVES; do
    compare "$set test_passives $k" "$(value $k "$OUT/log/${set}_passives")" "$(value $k "$OUT/log/deck_passives_tt")" $MATCH_TOL
  done
done

echo "6. Corners"
for src in deck $SETS; do
  ff=$(value f_ghz "$OUT/log/${src}_ringosc_ff"); tt=$(value f_ghz "$OUT/log/${src}_ringosc_tt"); ss=$(value f_ghz "$OUT/log/${src}_ringosc_ss")
  if awk -v a="$ff" -v b="$tt" -v c="$ss" 'BEGIN { exit !(a != "" && b != "" && c != "" && a > b && b > c) }'; then
    ok "$src ring oscillator: ff $ff > tt $tt > ss $ss GHz"
  else
    bad "$src ring oscillator ordering: ff '$ff' tt '$tt' ss '$ss'"
  fi
done
differ=""
for c in ff ss; do for k in $PASSIVES; do
  near "$(value $k "$OUT/log/deck_passives_$c")" "$(value $k "$OUT/log/deck_passives_tt")" 0 || differ="$differ $k($c)"
done; done
if [ -z "$differ" ]; then
  ok "deck passives: the same values in ff and ss as in tt"
else
  bad "deck passives: not the same as in tt:$differ"
fi

# The tree that TinyTapeout_Flows' shell sets PDK_ROOT to when a project selects ASAP7.
echo "7. PDK tree for TinyTapeout_Flows (nix/pdk.nix)"
if ! command -v nix-build >/dev/null 2>&1; then
  echo "  SKIP  needs nix-build (the template's shell builds this tree with Nix)"
elif ! TREE="$(nix-build "$OSNAP7/nix/pdk.nix" --no-out-link 2>"$OUT/log/pdk-nix")"; then
  bad "nix-build nix/pdk.nix failed: $(tail -n 1 "$OUT/log/pdk-nix")"
else
  TREE_MODELS="$TREE/asap7/libs.tech/ngspice"
  # Its models must equal the ones checked above. A build.py compile uses OpenVAF's official
  # release rather than Nix's, so there only the cards and the passives are compared.
  files="passives.spice cards/7nm_TT.pm cards/7nm_FF.pm cards/7nm_SS.pm"
  if [ -L "$ASAP7_MODELS" ] || grep -q '^OSNAP7 prebuilt' "$ASAP7_MODELS/build-info.txt" 2>/dev/null; then
    files="bsimcmg.osdi $files"
  fi
  differ=""
  for f in $files; do cmp -s "$TREE_MODELS/$f" "$ASAP7_MODELS/$f" || differ="$differ $f"; done
  if [ -z "$differ" ]; then
    ok "nix/pdk.nix: byte-identical to the models above ($files)"
  else
    bad "nix/pdk.nix: its models differ from $ASAP7_MODELS in:$differ"
  fi
  if [ $TEMPLATE -eq 1 ]; then
    # The template block of check 3, now with PDK_ROOT at the tree, as in the template's shell.
    pdktree() { ( export PDK_ROOT="$TREE" ASAP7_MODELS="$TREE_MODELS"; "$@" ); }
    mkdir -p "$OUT/netlist-pdktree"
    if pdktree env IN_NIX_SHELL="${IN_NIX_SHELL:-impure}" make -s -C "$BLK/build/schematic" update-pdk > "$OUT/log/pdktree-update-pdk" 2>&1; then
      ok "pdk tree: make update-pdk: $(grep -o 'PDK: [^ ]*' "$OUT/log/pdktree-update-pdk")"
    else
      bad "pdk tree: make update-pdk failed: $(tail -2 "$OUT/log/pdktree-update-pdk")"
    fi
    for tb in $TBS; do
      ( cd "$BLK/build/schematic" &&
        pdktree "$XSCHEM" -n -s -q -x -r -o "$OUT/netlist-pdktree" "$TESTS/$tb.sch" > "$OUT/log/xschem_pdktree_$tb" 2>&1 )
      netlist_ok "$OUT/netlist-pdktree/$tb.spice" "$OUT/log/xschem_pdktree_$tb" "pdk tree: netlisted $tb.sch"
    done
    if grep -q -F ".lib \"$TREE_MODELS/asap7.lib\" tt" "$OUT/netlist-pdktree/test_inv.spice" 2>/dev/null; then
      ok "pdk tree: the corner block loads the tree's own models"
    else
      bad "pdk tree: test_inv.spice does not load $TREE_MODELS/asap7.lib"
    fi
    sim "$OUT/netlist-pdktree" "$OUT/netlist-pdktree/test_inv.spice" "$OUT/log/pdktree_inv"
    for k in tphl tplh; do
      compare "pdk tree test_inv $k" "$(value $k "$OUT/log/pdktree_inv")" "$(value $k "$OUT/log/deck_inv")" $MATCH_TOL
    done
  fi
fi

if [ $RENDER -eq 1 ]; then
  echo "8. Render (visual check)"
  mkdir -p "$OUT/img"
  for f in "$TESTS"/*.sch "$XSCHEM_DIR"/asap7/*.sym; do
    name="$(basename "${f%.*}")"
    standalone_xschem -q -x -r --svg --plotfile "$OUT/img/$name.svg" "$f" > /dev/null 2>&1
    if command -v "$INKSCAPE" >/dev/null 2>&1; then
      "$INKSCAPE" --export-type=png --export-width=1600 --export-filename="$OUT/img/$name.png" "$OUT/img/$name.svg" > /dev/null 2>&1
    fi
  done
  echo "  images in $OUT/img"
fi

echo "$pass passed, $fail failed (logs and netlists in $OUT)"
[ $fail -eq 0 ]
