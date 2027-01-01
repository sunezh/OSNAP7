# OSNAP7: the complete ASAP7 PDK tree, in the open_pdks layout that TinyTapeout_Flows uses.
#
#   nix-build nix/pdk.nix       ->  result/asap7/libs.tech/xschem/   (OSNAP7's Xschem files)
#                                    result/asap7/libs.tech/ngspice    (the models)
#
# Set PDK_ROOT to the output, PDK=asap7 and ASAP7_MODELS=<output>/asap7/libs.tech/ngspice.
# TinyTapeout_Flows' .flows/env/osnap7.nix imports this file from a pinned OSNAP7 release
# and does exactly that when a project selects ASAP7.
#
# The models: the prebuilt release package for this system where models/sources.json pins
# one (fetched by Nix, then checked and installed by models/build.py --package, as without
# Nix), otherwise built by nix/models.nix. Both give byte-identical files (the packages are
# made from nix/models.nix's output; scripts/verify.sh compares them).
#
# Arguments:
#   pkgs      the caller's nixpkgs, used for the light steps only (fetching the package,
#             Python, copying), so a caller with its own nixpkgs downloads no second one.
#             Default: OSNAP7's pinned nixpkgs. nix/models.nix always uses the pinned one.
#   prebuilt  false builds the models with nix/models.nix even where a package exists.
{ system ? builtins.currentSystem, pkgs ? null, prebuilt ? true }:
let
  pins = builtins.fromJSON (builtins.readFile ../models/sources.json);
  p = if pkgs != null then pkgs else import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pins.nixpkgs.rev}.tar.gz";
    inherit (pins.nixpkgs) sha256;
  }) { inherit system; };

  # models/build.py's platform names.
  key = {
    x86_64-linux = "linux-x86_64";
    aarch64-linux = "linux-aarch64";
    aarch64-darwin = "macos-aarch64";
    x86_64-darwin = "macos-x86_64";
  }.${system} or null;
  asset = if key == null then null else pins.prebuilt.assets.${key} or null;

  # Only the files build.py needs (no __pycache__ from a working copy).
  scripts = builtins.path {
    name = "osnap7-model-scripts";
    path = ../models;
    filter = path: type: builtins.elem (baseNameOf path)
      [ "build.py" "asap7_models.py" "passives.py" "sources.json" ];
  };

  package = p.fetchurl {
    url = "https://github.com/${pins.prebuilt.repo}/releases/download/${pins.prebuilt.tag}/${asset.file}";
    inherit (asset) sha256;
  };
  # build.py records the package's file name in build-info.txt. Hand it a copy under the
  # release's own name: the store path's hash in that text would make the archive a runtime
  # dependency of the models.
  prebuiltModels = p.runCommand "osnap7-asap7-models" { nativeBuildInputs = [ p.python3 ]; } ''
    cp ${package} "$TMPDIR/${asset.file}"
    python3 -B ${scripts}/build.py --out $out --work "$TMPDIR/work" --package "$TMPDIR/${asset.file}"
  '';
  models = if prebuilt && asset != null then prebuiltModels else import ./models.nix { inherit system; };

  xschem = builtins.path { name = "osnap7-xschem"; path = ../pdk/asap7/libs.tech/xschem; };
in
# A copy of the Xschem folder, not a link: OSNAP7's xschemrc finds the models at ../ngspice
# after Tcl's `file normalize`, which would resolve a linked folder back to its source.
p.runCommand "osnap7-asap7-pdk" { } ''
  mkdir -p $out/asap7/libs.tech
  cp -r ${xschem} $out/asap7/libs.tech/xschem
  chmod -R u+w $out/asap7/libs.tech/xschem
  ln -s ${models} $out/asap7/libs.tech/ngspice
''
