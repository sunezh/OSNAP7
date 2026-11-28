# OSNAP7: the reference tools, from the same pinned nixpkgs as the models.
#
#   export PATH="$(nix-build nix/tools.nix --no-out-link)/bin:$PATH"
#
# Xschem 3.4.7 and ngspice 45, the versions scripts/verify.sh's reference values were
# measured with. CI puts this on PATH, and it works the same way locally. nixpkgs marks
# Xschem as broken on macOS, so there it has ngspice only: run `scripts/verify.sh
# --no-xschem`, or use an Xschem from elsewhere (see the README). This ngspice is built with
# OpenMP and starts 8 threads (its spinit sets num_threads=8), which makes small circuits
# much slower on macOS; scripts/verify.sh runs it with one (Research/template-and-ci.md §8).
#
# Also Python, for models/package.py: an archive's bytes (and so its SHA-256) depend on the
# Python and zlib that compress it, so CI packs every release with this pinned one.
#
# A plain environment rather than a nix-shell: on macOS, nix-shell starts the bash it
# finds through <nixpkgs> and, without a nixpkgs channel, falls back to macOS's bash 3.2,
# which nixpkgs refuses.
{ system ? builtins.currentSystem }:
let
  pins = builtins.fromJSON (builtins.readFile ../models/sources.json);
  pkgs = import (builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/${pins.nixpkgs.rev}.tar.gz";
    inherit (pins.nixpkgs) sha256;
  }) { inherit system; };
in
let
  # Only objdump (verify.sh's AVX-512 check), not all of binutils: ld, as and the rest would
  # shadow the system's own toolchain on PATH.
  objdump = pkgs.runCommand "objdump" { } ''
    mkdir -p $out/bin
    ln -s ${pkgs.binutils-unwrapped}/bin/objdump $out/bin/objdump
  '';
in
pkgs.buildEnv {
  name = "osnap7-tools";
  paths = [ pkgs.ngspice pkgs.python3 ] ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.xschem
    objdump
  ];
}
