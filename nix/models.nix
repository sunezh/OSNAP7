# OSNAP7: ASAP7 device models for ngspice, built from original sources (the Nix route).
#
#   nix-build nix/models.nix -o pdk/asap7/libs.tech/ngspice     (env.sh runs this)
#
# Every input is pinned in models/sources.json, which models/build.py (the route without
# Nix) reads too, so both routes build from exactly the same files:
#   ASAP7 cards  The-OpenROAD-Project/asap7_pdk_r1p7 (BSD-3-Clause)
#   BSIM-CMG     111.0.0 Verilog-A from OpenVAF-Reloaded's source tree (ECL-2.0)
#   OpenVAF      OpenVAF-Reloaded from nixpkgs (`openvaf`, binary openvaf-r). Only
#                nixos-unstable packages it; the pinned revision is prebuilt on
#                cache.nixos.org for x86_64-linux, aarch64-linux and aarch64-darwin.
# The conversion and the asap7.lib text come from models/asap7_models.py, and the passive
# components from models/passives.py, both shared with build.py.
#
# Output (the directory $ASAP7_MODELS points to):
#   bsimcmg.osdi  BSIM-CMG as a 4-terminal device, compiled with `--target_cpu generic` so
#                 it runs on any CPU of its architecture (a native build can contain
#                 AVX-512 instructions that crash ngspice on CPUs without them).
#   asap7.lib     sections tt / ff / ss. Each section loads bsimcmg.osdi itself (pre_osdi)
#                 and includes that corner's card, so a netlist needs a single line:
#                   .lib "$ASAP7_MODELS/asap7.lib" tt
#   passives.spice  metal resistors and MOM capacitors, included by every section
#   cards/        the ASAP7 cards converted for BSIM-CMG 111
#   licenses/     ASAP7 (BSD-3-Clause) and BSIM-CMG (ECL-2.0) license texts
#
# To update an input: edit models/sources.json, `source env.sh`, run scripts/verify.sh.
# `system` only needs setting to check another platform, e.g.
#   nix-instantiate nix/models.nix --argstr system aarch64-darwin
{ system ? builtins.currentSystem }:
let
  pins = builtins.fromJSON (builtins.readFile ../models/sources.json);
  pkgs = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pins.nixpkgs.rev}.tar.gz";
    inherit (pins.nixpkgs) sha256;
  }) { inherit system; };
  inherit (pkgs) lib;

  # The pinned files of one source, as a directory tree (the files build.py downloads).
  pinned = name:
    let src = pins.${name}; in
    pkgs.linkFarm "osnap7-${name}-sources" (lib.mapAttrsToList (file: sha256: {
      name = file;
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/${src.repo}/${src.rev}/${src.dir}${file}";
        inherit sha256;
      };
    }) src.files);
  asap7 = pinned "asap7";
  bsimcmg = pinned "bsimcmg";
  script = ../models/asap7_models.py;
  passives = ../models/passives.py;

  # Both routes must compile with the same OpenVAF-Reloaded version.
  pinnedOpenvaf = lib.removeSuffix "mob" (lib.removePrefix "v" pins.openvaf.version);

  # The packaged part: the OSDI, the cards and the licenses.
  compiled =
assert lib.assertMsg (pkgs.openvaf.version == pinnedOpenvaf)
  "nixpkgs has OpenVAF ${pkgs.openvaf.version}, but models/sources.json pins ${pins.openvaf.version}";
# runCommandCC rather than runCommand: openvaf-r links the .osdi with the C compiler.
pkgs.runCommandCC "osnap7-asap7-models" { nativeBuildInputs = [ pkgs.openvaf pkgs.python3 ]; } ''
  mkdir -p $out/cards $out/licenses
  python3 ${script} va ${bsimcmg} va
  for c in TT FF SS; do
    python3 ${script} card ${asap7}/models/hspice/7nm_''${c}_160803.pm $out/cards/7nm_$c.pm
  done
  cp ${asap7}/LICENSE $out/licenses/ASAP7-LICENSE
  cp va/LICENSE.txt $out/licenses/BSIM-CMG-LICENSE.txt
  cp va/NOTICE.txt $out/licenses/BSIM-CMG-NOTICE.txt

  openvaf-r --target_cpu generic $PWD/va/bsimcmg.va -o $out/bsimcmg.osdi
  # openvaf-r exits 0 even when its link step fails, leaving only object files behind.
  test -f $out/bsimcmg.osdi
  rm -f $out/*.o $out/*.o[0-9]*
  ${lib.optionalString (system == "x86_64-linux") ''
    if ${pkgs.binutils-unwrapped}/bin/objdump -d $out/bsimcmg.osdi | grep -q '%zmm'; then
      echo "bsimcmg.osdi contains AVX-512 instructions: --target_cpu generic did not apply" >&2
      exit 1
    fi
  ''}
  python3 ${script} lib $out
'';
in
# A step of its own, because bsimcmg.osdi contains its derivation's output path: any change to
# the derivation above changes that file, and with it every platform's release package.
pkgs.runCommand "osnap7-asap7-models" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  cp -r ${compiled} $out
  chmod -R u+w $out
  python3 ${script} lib $out
  python3 ${passives} $out
''
