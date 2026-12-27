#!/bin/bash
# Copyright 2026 The kink contributors
# SPDX-License-Identifier: Apache-2.0

# Runs the Bazel of an installed Rattle toolchain in the current folder's module, for what `rack` does not
# build: a program that takes kink from this repository.
#
#   tools/bazel.sh COMMAND [ARGUMENTS...]
#
# RATTLE_TOOLCHAIN names the toolchain's folder. The default is where `rack toolchain install 0.27.376` puts it.

set -euo pipefail
toolchain=${RATTLE_TOOLCHAIN:-${XDG_DATA_HOME:-$HOME/.local/share}/rattlerack/toolchains/0.27.376}
[ -x "$toolchain/bin/bazel" ] || { echo "error: $toolchain is no installed toolchain: run \`rack toolchain install 0.27.376\`, or set RATTLE_TOOLCHAIN" >&2; exit 1; }
[ $# -gt 0 ] || { echo "usage: $0 COMMAND [ARGUMENTS...]" >&2; exit 2; }
[ -f MODULE.bazel ] || { echo "error: $PWD has no MODULE.bazel" >&2; exit 1; }

command=$1
shift
flags=(
  "--override_module=rattle=$toolchain/rattle"
  "--registry=file://$toolchain/bootstrap-registry"
  "--distdir=$toolchain/distfiles"
  "--lockfile_mode=off"
)
case $command in
  build | run | test | cquery)
    flags+=(
      "--@rattle//bazel:antt=@rattle//:prebuilt_antt"
      "--define=checked=take"
      "--incompatible_strict_action_env"
      "--sandbox_default_allow_network=false"
    )
    ;;
esac
exec "$toolchain/bin/bazel" --nosystem_rc --nohome_rc "$command" "${flags[@]}" "$@"
