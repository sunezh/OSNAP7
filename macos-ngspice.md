# Handoff: why nixpkgs' ngspice is slow on macOS (for a session on the Mac)

**Written:** 2026-11-28 on Windows/WSL, at the end of ENV-4. The user decided (issues.md D6) to keep CI as it is and investigate this on the MacBook. notes/ is gitignored, so copy this folder to the Mac.

## What is known (CI, macos-26 runner, Apple Silicon, 3 vCPUs)
- **Slow:** nixpkgs' ngspice 45 (from `nix/tools.nix`, pinned nixpkgs 2786a2a, aarch64-darwin, store path `cz1zyn2wgn5r5vn23m4dy9n3qnbzjs2z-ngspice-45`) takes about 100 s for **each transient deck**: `scripts/decks/inv.sp` and `ringosc.sp` at tt, ff and ss. DC decks (`idsat.sp`) are instant.
- **Fast:** Homebrew's ngspice 47 on the same runner image runs the same decks in under 1 s each. It loads a byte-identical `bsimcmg.osdi` (the v0.2.0 `macos-aarch64` package equals the Nix build) and gives identical results.
- **Linux:** nixpkgs' ngspice 45 is fast there (all of verify.sh in about 10 s).
- **Not OpenMP's idle threads:** `OMP_NUM_THREADS=1` changed nothing (406 s against 410 s; run 46187811831). nixpkgs' darwin build lists `openmp` (LLVM's) as a build input; configure flags are `--enable-xspice --enable-cider --enable-osdi` on both systems.
- **Unknown:** whether a real Mac (8 cores, no VM) is slowed as much. ENV-3 ran the Nix route on the M1 without noting the time.

## Suggested steps on the Mac
1. Time one transient deck with each ngspice, using the same models:
   ```bash
   source ./env.sh            # Nix route, or build.py: the same .osdi either way
   T="$(nix-build nix/tools.nix --no-out-link)"
   cd scripts/decks
   time "$T/bin/ngspice" -b inv.sp > /dev/null
   time /opt/homebrew/bin/ngspice -b inv.sp > /dev/null
   ```
2. If the Nix one is slow:
   - **Profile it:** run `sample <pid> 10` while it runs (built into macOS), or use Instruments' Time Profiler. Look for where the time goes: inside `bsimcmg.osdi`, in ngspice's matrix solver (KLU or Sparse), in `libomp`, or in system calls.
   - **Compare the builds:** `otool -L` on both binaries, and `ngspice -v` (compile options).
3. Compare with nixpkgs' newer ngspice (`nix-shell -p ngspice` from a current nixpkgs) to see whether 46/47 fixes it.
4. If the cause is in the nixpkgs package, report it to nixpkgs with the numbers. If a newer version is fast, consider bumping the pin once OSNAP7 updates its nixpkgs revision. That changes the reference setup; see the README's "To update an input".

Not blocking: CI is correct, only slow (about 8½ min for the macOS Nix job; the whole run takes about 10 min).
