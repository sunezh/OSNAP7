# OSNAP7: the reference tools, from the same pinned nixpkgs as the models.
#
#   nix-shell nix/shell.nix --run 'source ./env.sh && scripts/verify.sh'
#
# Xschem 3.4.7 and ngspice 45, the versions scripts/verify.sh's reference values were
# measured with. CI uses this shell; it is also a quick way to get both tools locally.
# nixpkgs marks Xschem as broken on macOS, so there the shell has ngspice only: run
# `scripts/verify.sh --no-xschem`, or use an Xschem from elsewhere (see the README).
{ system ? builtins.currentSystem }:
let
  pins = builtins.fromJSON (builtins.readFile ../models/sources.json);
  pkgs = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pins.nixpkgs.rev}.tar.gz";
    inherit (pins.nixpkgs) sha256;
  }) { inherit system; };
in
pkgs.mkShellNoCC {
  name = "osnap7-tools";
  packages = [ pkgs.ngspice ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.xschem
    pkgs.binutils-unwrapped # objdump, for verify.sh's AVX-512 check
  ];
}
