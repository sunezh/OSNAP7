# OSNAP7: Xyce from the pinned nixpkgs, for scripts/cmg107_check.py only.
#
#   XYCE="$(nix-build nix/xyce.nix --no-out-link --max-jobs 0)/bin/Xyce" scripts/cmg107_check.py
#
# Xyce 7.10 has BSIM-CMG 107 built in (MOSFET level 107), the version the ASAP7 cards were
# made for, so it can run the original HSPICE cards. Nothing else in OSNAP7 needs it, and it
# is a large download, so it is not part of nix/tools.nix.
#
# `--max-jobs 0` allows downloads from cache.nixos.org only. Without it, a system the cache
# has no Xyce for would compile Xyce and Trilinos, which takes very long.
{ system ? builtins.currentSystem }:
let
  pins = builtins.fromJSON (builtins.readFile ../models/sources.json);
  pkgs = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pins.nixpkgs.rev}.tar.gz";
    inherit (pins.nixpkgs) sha256;
  }) { inherit system; };
in
pkgs.xyce
