# OSNAP7: switch the current shell to ASAP7.
#
#   ./env.sh                                  (in your TinyTapeout_Flows project)
#   source /path/to/OSNAP7/env.sh
#
# Exports PDK_ROOT and PDK, which the template's xschemrc and `make schematic` read, and
# ASAP7_MODELS for hand-written netlists:   .lib "$ASAP7_MODELS/asap7.lib" tt
#
# The template shell sets PDK=sky130A every time it starts, so source this again after
# each ./env.sh. Leaving and re-entering the template shell switches back to sky130.
# The first run builds the models (under a minute); after that Nix has them cached.

if [ -z "${BASH_VERSION:-}" ] || [ "${BASH_SOURCE[0]}" = "$0" ]; then
  echo "OSNAP7: run 'source env.sh' from bash; executing it cannot change your shell" >&2
  return 1 2>/dev/null || exit 1
fi

_osnap7_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_osnap7_models="$_osnap7_dir/pdk/asap7/libs.tech/ngspice"

# Always ask Nix: it is quick when nothing changed and rebuilds after nix/models.nix
# changes. -o makes the link a garbage-collection root, so the models stay installed.
if ! nix-build "$_osnap7_dir/nix/models.nix" -o "$_osnap7_models" \
    --extra-experimental-features flakes >/dev/null; then
  echo "OSNAP7: model build failed; ASAP7 not enabled" >&2
  unset _osnap7_dir _osnap7_models
  return 1
fi

export PDK_ROOT="$_osnap7_dir/pdk"
export PDK="asap7"
export ASAP7_MODELS="$_osnap7_models"

echo "OSNAP7: ASAP7 enabled (PDK_ROOT=$PDK_ROOT, PDK=$PDK)"
for _osnap7_tool in xschem ngspice; do
  if ! command -v "$_osnap7_tool" >/dev/null 2>&1; then
    echo "OSNAP7: warning: $_osnap7_tool is not on PATH; enter the template shell (./env.sh) first" >&2
  fi
done
# The models are OSDI 0.4 (openvaf-r), which ngspice loads from version 44 on. Older
# ngspice (for example a distribution's /usr/bin/ngspice-42) also cannot expand
# $ASAP7_MODELS in .lib paths.
_osnap7_ngv="$(ngspice -v 2>/dev/null | sed -n 's/.*ngspice-\([0-9][0-9]*\).*/\1/p' | head -n 1)"
if [ -n "$_osnap7_ngv" ] && [ "$_osnap7_ngv" -lt 44 ]; then
  echo "OSNAP7: warning: $(command -v ngspice) is ngspice-$_osnap7_ngv; the ASAP7 models need ngspice 44 or newer (the template shell has 45)" >&2
fi
unset _osnap7_dir _osnap7_models _osnap7_tool _osnap7_ngv
