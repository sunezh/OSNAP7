# Template integration and continuous integration: Research

Research for two OSNAP7 tasks: letting the TinyTapeout_Flows template select ASAP7 itself (ENV-1), and continuous integration with prebuilt model packages for each platform (ENV-4). Written 2026-11-28. Measurements were made on x86-64 Linux with Nix 2.31, unless marked otherwise. The general project research is in [resources.md](resources.md); this file is separate because of its length.

## 1. Key findings

1. **The template can carry ASAP7 itself with a small change.** Its Nix shell already passes a `type` argument from `env.sh`. A second argument (`pdk`) and a few lines of shell hook can export `PDK_ROOT`, `PDK` and `ASAP7_MODELS`, so a separate `source` step is no longer needed. Nix evaluates lazily, so sky130 projects would fetch nothing extra.
2. **The PDK switch must come after the template's volare block.** That block deletes the whole `$HOME/.volare` directory if `$PDK_ROOT/$PDK` is missing. Setting `PDK=asap7` before it would remove the installed sky130 PDK.
3. **The digital flow reads `PDK` and `PDK_ROOT` from the environment.** OpenLane is called with `--pdk $(PDK) --pdk-root $(PDK_ROOT)`, and the cocotb verification reads `$(PDK_ROOT)/sky130A/...`. A shell that selects ASAP7 for everything therefore breaks digital work in mixed projects.
4. **Template changes reach only new projects.** A project copies `.flows/` when it is created from the template and then evolves on its own, with no link back to the template. Existing projects need the change copied in by hand, so the change should be small and mostly in one new file.
5. **The prebuilt model package is about 700 times smaller than a Nix build's downloads.** The package is 230 KB. Building with Nix downloads OpenVAF-Reloaded with LLVM 21 (166 MB compressed, 638 MB unpacked) plus a toolchain from a second nixpkgs revision. This matters most where the Nix store does not persist, such as the template's macOS container.
6. **The model build is reproducible bit for bit.** `nix-build --check` rebuilds the models with an identical result, and packing them again reproduces the published v0.1.0 package's SHA-256 exactly. CI can therefore check that a release matches what the repository builds.
7. **`scripts/verify.sh` is ready for CI on Linux.** With no display (`DISPLAY` and `WAYLAND_DISPLAY` unset), using Xschem 3.4.7 and ngspice-45 from OSNAP7's pinned nixpkgs, it passes 58/58 in 15 seconds, including the template check.
8. **macOS is limited in the pinned nixpkgs** (§6):
   - Xschem is marked broken on Apple Silicon.
   - Intel Macs are no longer supported at all.

## 2. How the template sets up the PDK (TinyTapeout_Flows `main` @ 77aa98a)

### Shell entry
- `env.sh` passes its first argument as `--argstr type <analog|digital|mixed>` to `nix-shell .flows/env/shell.nix`. Without an argument it detects the type from the `analog/` and `digital/` folders.
- On macOS, `env.sh` hands over to the Docker route (§2, "macOS").
- Nix passes only the arguments a function declares and silently ignores the rest. A newer `env.sh` that passes `--argstr pdk …` therefore still works with an older `shell.nix` that has no `pdk` argument.

### Order of the shell hook
1. `PDK=sky130A`, `PDK_ROOT=$HOME/.volare` and a pinned `PDK_VERSION` are exported.
2. A Python virtual environment is created in the project, and volare is installed into it.
3. **Cleanup.** If `$PDK_ROOT/volare/sky130/versions` exists:
   - all other sky130 versions are deleted;
   - **if `$PDK_ROOT/$PDK` does not exist, `$HOME/.volare` is deleted entirely**.
4. `volare enable --pdk sky130 $PDK_VERSION` installs or activates sky130 under `$PDK_ROOT`.
5. The analog hook (`Analog.nix`), then the digital hook (`Digital.nix`).
6. A summary that prints `PDK: $PDK in $PDK_ROOT`.

Consequences:
- **Order.** The ASAP7 variables can only be exported after steps 3 and 4. Before step 3, the cleanup would delete sky130. Before step 4, volare would install sky130 into OSNAP7's directory, because volare installs into `$PDK_ROOT`.
- **Keeping sky130 costs nothing.** Leaving steps 1–4 unchanged keeps sky130 installed and active in `$HOME/.volare`, so going back to sky130 means re-entering the shell without ASAP7. After the first installation, `volare enable` only checks the existing install.

### What reads the PDK variables

| Consumer | Reads | Effect of `PDK=asap7` |
|---|---|---|
| Analog hook (`Analog.nix`) | `KLAYOUT_PATH=$PDK_ROOT/$PDK/libs.tech/klayout`; registers sky130 KLayout technology files only if that folder exists; `XSCHEM_LIBRARY_PATH` | KLayout gets no technology (ASAP7 has none in OSNAP7 yet); the sky130 registration is skipped. Exporting before the analog hook means a later ASAP7 KLayout setup is picked up automatically. |
| Schematic `xschemrc` and Makefile (copied into each block) | `$PDK_ROOT/$PDK`, sourced and checked | Works unchanged (resources.md §6). |
| `make spice` | hand-written netlists | Need `ASAP7_MODELS` in the environment. |
| Layout and validation Makefiles | `$(PDK_ROOT)/$(PDK)/libs.tech/{magic,netgen,klayout}` and literal `sky130A.magicrc` | Fail: ASAP7 has no Magic, Netgen or KLayout DRC/LVS files. They don't apply to ASAP7 anyway. |
| Digital synthesis Makefile | `PDK ?= sky130A`, `PDK_ROOT ?= $HOME/.volare`, then `openlane --pdk $(PDK) --pdk-root $(PDK_ROOT)` | Fails: OpenLane has no ASAP7 support. |
| Digital verification Makefile | `$(PDK_ROOT)/sky130A/libs.ref/...` | Fails: `PDK_ROOT` would no longer contain sky130A. |

### Projects and template updates
- A project is created from the template (GitHub's "Use this template") and then owns its `.flows/`. Projects do change these files themselves, for example by adding their own Nix files.
- There is no update mechanism. A template improvement reaches an existing project only if someone copies it in.

### macOS (observations only; this belongs to the macOS task)
On Darwin, `env.sh` runs `.flows/env/mac_shell.sh`. It builds a `linux/amd64` Docker image and starts it with `--rm`, mounting the project at `/workspace`. Inside, it runs `nix-shell` without a file argument.

Apparent problems:
- The template has no `shell.nix` in the project root, only `.flows/env/shell.nix`.
- The copies of the Nix files that the image's Dockerfile places in `/workspace` are hidden by the mount.
- The `type` argument is not forwarded into the container.

Any change to the shell's arguments has to be carried through this route too, in whatever form the macOS work settles on.

## 3. Ways to select the PDK

| Option | Persistence | Pros | Cons |
|---|---|---|---|
| `env.sh` argument: `./env.sh analog asap7` | none; typed every time | Matches the existing `type` argument; trivial | Not much better than the current extra `source` step; needs the type too, so `./env.sh "" asap7` for auto-detection |
| Project file at the root, e.g. `project.cfg` containing `PDK=asap7` | committed with the project | Set once, shared with everyone who clones the project. Can be read by `shell.nix` itself (relative to its own location), so every entry route that uses the project's `shell.nix` honours it. | A new file convention in the template |
| Environment variable: `PDK=asap7 ./env.sh` | per user shell | No new files | `PDK` may already be set for unrelated reasons (for example from an earlier `source` of OSNAP7's `env.sh`), so it would switch projects unintentionally |
| Per block, in `analog/<block>/build/config.mk` | committed per block | Mixed projects could keep sky130 for digital work | Shell-wide variables (`ASAP7_MODELS`, KLayout, `make spice`) still need one PDK. Blocks get copies of the Makefile and `xschemrc` at creation, so existing blocks would not follow. Mixing PDKs in one design has no real use. |

The option most in line with "PDK=asap7 in a project's config" is a project file. The `env.sh` argument can serve as a one-off override on top of it.

## 4. Ways to fetch OSNAP7 from the template

| Option | Pinned | Pros | Cons |
|---|---|---|---|
| **Nix `fetchTarball` of a release tag** (URL plus SHA-256) in one template file | yes | Reproducible, and only evaluated when ASAP7 is selected. Updating means changing two strings. Nothing appears in the project. The hash covers the unpacked content, so changes to GitHub's archive compression don't affect it. | The template pins a version, so new OSNAP7 releases need a template update to reach projects |
| `git clone` into the project (e.g. `.tools/OSNAP7`, which the template already ignores) and `source` its `env.sh` in the hook | only with a tag | Easy to modify locally; reuses `env.sh` unchanged | Network access and Git operations inside a shell hook; the clone and the model build happen per project; not pure |
| Flake input (`builtins.getFlake`) | if a revision is given | The template already uses this for EDA-Packaged | OSNAP7 has no `flake.nix`; pure evaluation forbids `builtins.currentSystem`, which OSNAP7's Nix file uses; adds surface for no gain over `fetchTarball` |

For OSNAP7 development, a template that accepts a local OSNAP7 path instead of the pin lets a working copy be tested in a real project.

- **Import the local path, don't copy it.** Importing `<path>/nix/<file>.nix` straight from the working copy evaluates it in place, and only the folders it references are copied into the Nix store. Copying the whole working copy into the store first would also take its `build/` folder.
- **Garbage collection.** `nix-shell` does not register its inputs as garbage-collection roots, so the OSNAP7 store paths can be collected while no shell is open.
  - The next shell entry re-creates them at the same paths, because store paths depend only on the inputs.
  - Netlists that Xschem wrote earlier contain those paths, and they stay valid after re-entry.

## 5. Models inside the template shell

### A PDK tree for the template
The template's `xschemrc` needs a directory `$PDK_ROOT/asap7/libs.tech/xschem/` with OSNAP7's `xschemrc`. OSNAP7's `xschemrc` finds the models at `../ngspice`, relative to its own directory after `file normalize`.

- **The `xschem` folder must be a copy, not a symbolic link.** Tcl's `file normalize` resolves symbolic links in every path component except the last. A linked `xschem` folder would therefore send the model path back into the OSNAP7 source tree, where no models exist.
- **The `ngspice` folder may be a link** to the model build. The netlists then contain `<pdk tree>/asap7/libs.tech/ngspice/asap7.lib`, and `asap7.lib` refers to the model build's own path.
- The model build has no runtime references to other store paths, so the finished tree is self-contained.

### Building or downloading

| Route | First use | Later uses | Availability |
|---|---|---|---|
| Nix build (`nix/models.nix`) | The pinned nixos-unstable tarball, OpenVAF-Reloaded and LLVM 21 (166 MB compressed), Python and a toolchain from that revision. About a minute. | Nothing while the store keeps it. In the template's macOS container (`--rm`), everything except the tarball is downloaded again on every start. | Every system where nixpkgs has OpenVAF (§6) |
| Prebuilt package through Nix (`fetchurl` of the pinned release asset, SHA-256 from `models/sources.json`) | 230 KB, plus writing `asap7.lib` | Same | Only platforms with a published package (Linux x86-64 today) |

- **The prebuilt route can reuse `models/build.py --package <file>`.** Inside a Nix build, `build.py` already:
  - checks the file's SHA-256 against `sources.json`;
  - refuses a package whose recorded inputs don't match the pins;
  - writes `asap7.lib` for the output folder.

  The one obstacle is its fixed work folder inside the source tree, which is read-only in the Nix store. A configurable or temporary work folder removes it.
- **The light steps can use the template's nixpkgs.** Fetching the package and running Python need nothing from the pinned nixos-unstable revision, so that revision is only needed when the models are actually compiled.
- **Both routes give identical files.** Because the build is reproducible (§7), the prebuilt package contains exactly the files a local Nix build would produce. Using it works like a binary cache.

## 6. Platform support in the pinned nixpkgs (nixos-unstable 2786a2a, `26.11pre`)

| System | OpenVAF-Reloaded 24.0.1 | ngspice | Xschem | On cache.nixos.org |
|---|---|---|---|---|
| x86_64-linux | yes | 45 | 3.4.7 | all three |
| aarch64-linux | yes | 45 | 3.4.7 | all three |
| aarch64-darwin | yes | 45 | **marked broken** (refuses to evaluate) | OpenVAF, ngspice |
| x86_64-darwin | — | — | — | Nixpkgs 26.11 dropped this system entirely ("Nixpkgs 26.11 has dropped support for x86_64-darwin"); the 26.05 branch is the last to support it. |

Consequences:
- The Nix route covers both Linux architectures and Apple Silicon, but **not Intel Macs**. There the only route is `models/build.py`, compiling with OpenVAF-Reloaded's official `macos-x86_64` release.
- On Apple Silicon, Nix can provide the models and ngspice but not Xschem. Xschem has to come from elsewhere (MacPorts has 3.4.6, or a build from source). On macOS, a full `verify.sh` run therefore depends on how Xschem is installed there.
- `models/build.py` knows three platform keys: `linux-x86_64`, `macos-aarch64` and `macos-x86_64`. ARM Linux would need a fourth, `linux-aarch64`, but only for prebuilt packages: OpenVAF-Reloaded publishes no ARM Linux release to compile with.

## 7. Reproducibility and release order

- `nix-build nix/models.nix --check` rebuilds the derivation and compares the result. It found no difference.
- `models/package.py` writes a deterministic archive, with fixed order, owners, permissions and timestamps. Run on this build, it reproduced the v0.1.0 asset's SHA-256 (`bf95ff8c…`).
- **Order of a release.** The commit that a release tag points to already contains the package's SHA-256 in `models/sources.json`:
  1. Build and hash the package.
  2. Commit the hash.
  3. Tag the commit.
  4. Upload the identical file to the release.

  A CI release job can therefore rebuild the package from the tagged commit and refuse to publish unless the hashes match.
- **Not yet confirmed: reproducibility across machines and on macOS.** A CI build on a different machine reproducing the same hash would confirm the first. On macOS, ld64's UUIDs and ad-hoc signatures are content-derived and expected to be deterministic, but this is untested.
- **Confirmed by CI (2026-11-28), with one condition.**
  - A CI build on another machine reproduced the Linux x86-64 package exactly.
  - On macOS, the models and the uncompressed archive were identical across two machines, but the compressed archive was not. gzip output depends on the compression level, and Python's default level differs between versions: 9 in 3.9, 3.12 and 3.14, and 6 in the Python of the macOS runner.
  - A reproducible package therefore needs an explicit compression level. A pinned Python and zlib remove the remaining dependence on the host. zlib 1.3 and 1.3.2 produced identical output.
- **Tags and package files are independent.** The package records only the model inputs (`asap7`, `bsimcmg`, `openvaf`, `nixpkgs`, the converter's SHA-256), not the release tag. A new release whose models are unchanged contains a byte-identical package, and an older release's asset stays valid. A release that only changes code doesn't need new assets.

## 8. Continuous integration on GitHub Actions

### Hosted runners (November 2026)

| Label | OS / CPU | Notes |
|---|---|---|
| `ubuntu-latest`, `ubuntu-26.04` | Ubuntu 26.04, x64 | `ubuntu-latest` moved from 24.04 to 26.04 in October–November 2026 |
| `ubuntu-24.04` | Ubuntu 24.04, x64 | |
| `ubuntu-26.04-arm`, `ubuntu-24.04-arm` | arm64 | |
| `macos-latest`, `macos-26`, `macos-15` | Apple Silicon | |
| `macos-26-intel`, `macos-15-intel` | Intel | the remaining Intel images; macOS 26 is Apple's last release for Intel Macs |

Standard hosted runners, including the arm64 and macOS ones, cost nothing for public repositories.

### Current major versions of the actions involved
- `actions/checkout` v7
- `actions/upload-artifact` v7, `actions/download-artifact` v8
- `cachix/install-nix-action` v32 (v32.1.0)
- Nix store caching is optional; options are `DeterminateSystems/magic-nix-cache-action` v15 and `nix-community/cache-nix-action` v7. Without a cache, a job downloads the model build's inputs and the tools from cache.nixos.org (a few hundred MB, typically one to two minutes).
- Releases can be created with the GitHub CLI, which is preinstalled on hosted runners, and the job's `GITHUB_TOKEN` with `contents: write`. No third-party release action is needed.
- Workflow files can only be pushed with a token that has the `workflow` scope. The GitHub CLI's default login includes it.

### Tool sources for the checks

| Source | ngspice | Xschem | Use |
|---|---|---|---|
| OSNAP7's pinned nixpkgs | 45 | 3.4.7 | The reference values' own setup: deterministic results |
| Ubuntu 26.04 packages | 45.2 | 3.4.4 | A real distribution without Nix: the README's "no Nix" route, with `models/build.py` downloading the prebuilt package. Debian, which Ubuntu's packages come from, builds ngspice with OSDI support. |
| Ubuntu 24.04 packages | 42 | 3.4.4 | Too old (OSDI 0.4 needs ngspice 44) |

Xschem's headless netlisting (`-x`, no window) needs no X server, as the measurement in §1 shows.

- **Running for the first time.** Xschem's very first run on a machine prints a line about creating `~/.xschem` before its version, so a script that reads the version should match the `XSCHEM V…` line rather than take the first line.
- **Ubuntu 26.04.** In an `ubuntu:26.04` container, Ubuntu's own ngspice 45.2 and Xschem 3.4.4, with models from `models/build.py` (the published package), pass every check of `verify.sh` (58/58), including the template check.
- **Xschem on macOS runners.**
  - MacPorts has no prebuilt archive for `xschem` 3.4.6: its build server fails the port on every builder (macOS 10.12 to 27, Intel and arm64, September–October 2026).
  - Homebrew has no Xschem, and its Tk is built for Aqua, not X11.
  - nixpkgs marks Xschem as broken on macOS.

  Checking Xschem on a macOS runner would therefore mean compiling Xschem, plus Tk and cairo with X11, on every run. The models and the ngspice decks need only ngspice, which Homebrew (47) and nixpkgs (45) both provide prebuilt.
- **nix-shell on macOS runners.** `nix-shell` starts the bash it finds through `<nixpkgs>`. Without a nixpkgs channel, as on a fresh CI installation, it falls back to the bash on PATH. On macOS that is `/bin/bash` 3.2, which nixpkgs' setup refuses. A tool environment built with `nix-build` and put on PATH avoids the question entirely.
- **Starting a workflow by hand.** GitHub can only start a workflow manually once the workflow file is on the default branch. A release-packaging workflow that is meant to be tried on a branch first therefore can't rely on manual runs. Building the packages as part of the normal push workflow avoids that.

### What a release workflow has to respect
- A package's hash must be in `sources.json` before the tag (§7). The packages for platforms the maintainer can't build locally (ARM Linux, macOS) therefore have to come from a CI run before the tag, for example a manually started run that prints the hashes, followed by a rebuild on the tag that must reproduce them.
- `models/build.py` prefers a prebuilt package whenever `sources.json` lists one for the platform. Adding macOS packages would make macOS users install them instead of compiling, so no compiler would be needed there either.
- Before publishing a macOS package, two things need checking:
  - that the `.osdi` links only to system libraries (`otool -L`);
  - that ngspice loads it.

  The macOS task covers both.

### nixpkgs' ngspice on macOS: OpenMP threads

On CI's macOS runners (Apple Silicon, 3 vCPUs), nixpkgs' ngspice 45 takes about 100 s for each transient deck that Homebrew's ngspice 47 runs in under a second, with identical results. Measured on an M1 (8 cores, 2026-11-28):

| ngspice | `inv.sp` (transient) | `idsat.sp` (DC) |
|---|---|---|
| nixpkgs 45, default (8 threads) | 0.9–1.6 s (3.7–8.4 s CPU time) | 0.04 s |
| nixpkgs 45, `set num_threads=1` | 0.04 s | 0.04 s |
| Homebrew 47 | 0.04–0.06 s | 0.04 s |
| nixpkgs 45, default, 6 of 8 cores kept busy | 58.7 s | – |
| nixpkgs 45, `set num_threads=1`, 6 of 8 cores kept busy | 0.05 s | – |

The busy-core case reproduces CI's slowdown. All runs give the same delays, to every printed digit.

- **Cause:**
  - nixpkgs builds ngspice with OpenMP on both systems: LLVM's `libomp` on macOS (an explicit build input), and GCC's `libgomp` on Linux. Homebrew's ngspice links no OpenMP runtime.
  - With OpenMP compiled in, ngspice's startup script (`spinit`) sets `set num_threads=8`.
  - ngspice's loader for OSDI devices (`OSDIload`) opens a parallel region on every Newton iteration (`__kmpc_fork_call` in a profile). With a few BSIM-CMG instances, the work per region is tiny. Most of the time goes to `libomp`'s waiting and task stealing: in one profile, only about 2% of the samples were inside `bsimcmg.osdi`.
  - When fewer cores are free than there are threads, as on a 3-vCPU virtual machine, each region also waits for descheduled threads.
  - On Linux, the same 8 threads with `libgomp` are fast: the whole `verify.sh` takes about 10 s there.
- **What does not help:**
  - `OMP_NUM_THREADS=1`, because ngspice sets the thread count itself from `num_threads`, after the environment is read. `KMP_BLOCKTIME=0` doesn't help either.
  - `OMP_WAIT_POLICY=passive` only roughly halves the time.
  - `ngspice -D num_threads=1` has no effect, because `spinit` runs afterwards and sets 8.
- **What helps:** `set num_threads=1` in a `.spiceinit` file. ngspice reads one such file after `spinit`. It takes the first it finds in `$SPICE_USERINIT_DIR`, then the current directory, then the home directory. ngspice 45 and 47 both honour `SPICE_USERINIT_DIR`. With it, `verify.sh --no-xschem` on the M1 drops from 4 s to under 1 s. On CI, the macOS Nix job dropped from 7 min 54 s to 1 min 34 s, and its verify step from 6 min 44 s to 10 s. The whole run dropped from about 9 min to 2½ min.
- **Large circuits:** whether more threads speed up ASAP7 circuits with many devices was not measured.

## 9. Open points carried into the plans

- Where the project file lives and what it is called (§3).
- Whether ASAP7 is allowed in mixed projects (warning) or only in analog ones (§2, digital flow).
- How the template's macOS container route passes the new argument (depends on the macOS task).
- Whether Intel Macs get a prebuilt package, made by `build.py` rather than Nix (§6).
- Whether CI publishes releases itself or prepares drafts for a maintainer to publish (§8).

## 10. Outcome of the template integration (ENV-1)

- **A sky130 shell can stay byte-identical.** Shell-hook additions that are empty strings for the default PDK, appended to existing lines, leave the shell derivation of a sky130 project exactly as before. Comparing derivation paths (`nix-instantiate`) proves that no sky130 project changes.
- **Project file.** A `PDK=<name>` line in `project.cfg`, read with `builtins.pathExists` and `builtins.readFile` relative to the shell file, works for every route that enters through the project's own `shell.nix`, the macOS container included. Spaces, comments and CRLF line endings are tolerated.
- **Store-path text in outputs becomes a dependency.** If a build writes a store path (or just its hash, such as a file name taken from a store path) into its output, Nix's reference scanner makes that path a runtime dependency. A downloaded archive whose name was recorded in a text file stayed alive with every shell that used the models.
- **Content-addressed downloads can be seeded.** `nix-store --add-fixed sha256 <file>` gives exactly the store path that `fetchurl` with the same name and SHA-256 produces. A CI job can therefore build an artifact, add it, and test a Nix expression that would download it from a release that doesn't exist yet.
- **Measured** (x86-64 Linux, template environment already present): entering an ASAP7 shell the first time builds only the tree, a 0.14 MiB download. A full headless run takes 37 s, including the template's own pip steps: the shell, `make update-pdk`, four netlists, four simulations and `make spice`.

## Sources

- GitHub Actions runner images and labels: [actions/runner-images README](https://github.com/actions/runner-images); [Ubuntu 26.04 general availability](https://github.com/actions/runner-images/issues/14747); [macOS 15 Intel image](https://github.com/actions/runner-images/issues/13045).
- [cachix/install-nix-action releases](https://github.com/cachix/install-nix-action/releases).
- Debian ngspice package descriptions ("compiled Verilog-A models through the built-in OSDI interface"): [trixie](https://packages.debian.org/trixie/ngspice), [unstable](https://packages.debian.org/unstable/electronics/ngspice).
- Nixpkgs dropping x86_64-darwin: the evaluation error of the pinned revision, which links to the [nixpkgs release notes](https://nixos.org/manual/nixpkgs/unstable/release-notes#x86_64-darwin-26.11).
- TinyTapeout_Flows: [UW-ASIC/TinyTapeout_Flows](https://github.com/UW-ASIC/TinyTapeout_Flows), branch `main` at 77aa98a.
