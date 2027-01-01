# OSNAP7: switch the current shell to ASAP7.
#
#   source /path/to/OSNAP7/env.sh        (from bash or zsh)
#
# Exports PDK_ROOT and PDK, which the TinyTapeout_Flows xschemrc and `make schematic`
# read, and ASAP7_MODELS for hand-written netlists:   .lib "$ASAP7_MODELS/asap7.lib" tt
#
# In a TinyTapeout_Flows project, run ./env.sh first and source this afterwards: the
# template shell sets PDK=sky130A every time it starts. Leaving and re-entering the
# template shell switches back to sky130.
#
# The models (pdk/asap7/libs.tech/ngspice) come from one of two places:
#   models/build.py  if it has installed them (no Nix needed), they are used as they are,
#                    after checking they were installed for this platform and location;
#   Nix              otherwise nix/models.nix builds them: about a minute the first time,
#                    then a quick check that also picks up changes to the pinned inputs.

# Find this file whether sourced from bash or zsh, and refuse to run as a program:
# a child process cannot change your shell's variables.
if [ -n "${BASH_VERSION:-}" ]; then
  if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    echo "OSNAP7: run 'source env.sh'; executing it cannot change your shell" >&2
    exit 1
  fi
  _osnap7_self="${BASH_SOURCE[0]}"
elif [ -n "${ZSH_VERSION:-}" ]; then
  case "${ZSH_EVAL_CONTEXT:-}" in
    *:file*) ;;
    *) echo "OSNAP7: run 'source env.sh'; executing it cannot change your shell" >&2
       exit 1 ;;
  esac
  eval '_osnap7_self="${(%):-%x}"'
else
  echo "OSNAP7: env.sh needs bash or zsh" >&2
  return 1 2>/dev/null || exit 1
fi

_osnap7_dir="$(cd "$(dirname "$_osnap7_self")" && pwd)"
_osnap7_models="$_osnap7_dir/pdk/asap7/libs.tech/ngspice"
_osnap7_ok=1

case "$_osnap7_dir" in
  *[[:space:]]*)
    echo "OSNAP7: ngspice cannot use paths with spaces; move OSNAP7 out of: $_osnap7_dir" >&2
    _osnap7_ok=0 ;;
esac

if [ "$_osnap7_ok" = 1 ]; then
  if [ -d "$_osnap7_models" ] && [ ! -L "$_osnap7_models" ]; then
    # Installed by models/build.py: used as it is (run build.py again to update), if it was
    # installed for this platform and this location. Otherwise ngspice would fail later with
    # a confusing message, e.g. for a folder installed in the template's Linux container on
    # a Mac (the container sees the same folder), or in a clone that has since moved.
    _osnap7_built="$(sed -n 's/^Platform: *//p' "$_osnap7_models/build-info.txt" 2>/dev/null | head -n 1)"
    case "$(uname -s)-$(uname -m)" in
      Linux-x86_64)  _osnap7_here="linux-x86_64" ;;
      Linux-aarch64) _osnap7_here="linux-aarch64" ;;
      Darwin-arm64)  _osnap7_here="macos-aarch64" ;;
      Darwin-x86_64) _osnap7_here="macos-x86_64" ;;
      *)             _osnap7_here="" ;;  # build.py has no models for it: nothing to compare
    esac
    _osnap7_osdi="$(sed -n 's/^pre_osdi //p' "$_osnap7_models/asap7.lib" 2>/dev/null | head -n 1)"
    if [ ! -f "$_osnap7_models/asap7.lib" ] || [ ! -f "$_osnap7_models/bsimcmg.osdi" ]; then
      echo "OSNAP7: $_osnap7_models is incomplete; run: python3 $_osnap7_dir/models/build.py" >&2
      _osnap7_ok=0
    elif [ -n "$_osnap7_here" ] && [ -n "$_osnap7_built" ] && [ "$_osnap7_built" != "$_osnap7_here" ]; then
      echo "OSNAP7: the models in $_osnap7_models were installed for $_osnap7_built, not for this machine ($_osnap7_here)." >&2
      echo "  To reinstall them for this machine, run: python3 $_osnap7_dir/models/build.py" >&2
      echo "  To use OSNAP7 on both (e.g. natively and in the template's container), use one clone for each." >&2
      _osnap7_ok=0
    elif [ ! "$_osnap7_osdi" -ef "$_osnap7_models/bsimcmg.osdi" ]; then
      echo "OSNAP7: the models were installed for another location: asap7.lib loads ${_osnap7_osdi:-no OSDI file}" >&2
      echo "  asap7.lib holds absolute paths; run: python3 $_osnap7_dir/models/build.py" >&2
      _osnap7_ok=0
    else
      _osnap7_route="models/build.py"
      # Installed before OSNAP7 had passive components: the transistors still work.
      if [ ! -f "$_osnap7_models/passives.spice" ]; then
        echo "OSNAP7: warning: these models have no resistors and capacitors yet (res_m1-res_m9, cap_mom)." >&2
        echo "  To add them, run: python3 $_osnap7_dir/models/build.py" >&2
      fi
    fi
  elif command -v nix-build >/dev/null 2>&1; then
    # Ask Nix every time: quick when nothing changed, and it rebuilds after the pinned
    # inputs change. -o makes the link a garbage-collection root, so the models stay.
    if nix-build "$_osnap7_dir/nix/models.nix" -o "$_osnap7_models" >/dev/null; then
      _osnap7_route="Nix"
    else
      echo "OSNAP7: model build failed; ASAP7 not enabled" >&2
      _osnap7_ok=0
    fi
  elif [ -f "$_osnap7_models/asap7.lib" ]; then
    _osnap7_route="Nix (existing build; nix-build is not on PATH)"
  else
    echo "OSNAP7: no ASAP7 models yet. Install Nix and source env.sh again, or run:" >&2
    echo "  python3 $_osnap7_dir/models/build.py" >&2
    _osnap7_ok=0
  fi
fi

if [ "$_osnap7_ok" = 1 ]; then
  export PDK_ROOT="$_osnap7_dir/pdk"
  export PDK="asap7"
  export ASAP7_MODELS="$_osnap7_models"
  echo "OSNAP7: ASAP7 enabled (models: $_osnap7_route; PDK_ROOT=$PDK_ROOT, PDK=$PDK)"
  if ! command -v xschem >/dev/null 2>&1; then
    echo "OSNAP7: warning: xschem is not on PATH (in a TinyTapeout_Flows project, run ./env.sh first)" >&2
  fi
  # The models are OSDI 0.4, which ngspice loads from version 44 on. Older ngspice (for
  # example a distribution's ngspice-42) also cannot expand $ASAP7_MODELS in .lib paths.
  if command -v ngspice >/dev/null 2>&1; then
    _osnap7_ngv="$(ngspice -v 2>/dev/null | sed -n 's/.*ngspice-\([0-9][0-9]*\).*/\1/p' | head -n 1)"
    if [ -n "$_osnap7_ngv" ] && [ "$_osnap7_ngv" -lt 44 ]; then
      echo "OSNAP7: warning: $(command -v ngspice) is ngspice-$_osnap7_ngv; the ASAP7 models need ngspice 44 or newer" >&2
    fi
  else
    echo "OSNAP7: warning: ngspice is not on PATH (in a TinyTapeout_Flows project, run ./env.sh first)" >&2
  fi
fi

unset _osnap7_self _osnap7_dir _osnap7_models _osnap7_route _osnap7_ngv _osnap7_built _osnap7_here _osnap7_osdi
# The status of `source env.sh`: success only if ASAP7 was enabled.
if [ "$_osnap7_ok" = 1 ]; then unset _osnap7_ok; true; else unset _osnap7_ok; false; fi
