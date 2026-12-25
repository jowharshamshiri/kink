#!/bin/bash
# Copyright 2026 The kink contributors
# SPDX-License-Identifier: Apache-2.0

# Checks that src/tables.rt is what table/ makes from Unicode's files, that kink agrees with those files on every character, and
# that it passes every case of GraphemeBreakTest.txt, WordBreakTest.txt and LineBreakTest.txt.
#
#   conformance/run.sh           fails if one of these does not hold
#   conformance/run.sh --table   writes src/tables.rt anew
#
# DATA names a folder for Unicode's files, which fetch.sh fills. By default they go in conformance/data, which git leaves alone.

set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[ $# = 0 ] || [ "$*" = --table ] || { echo "usage: $0 [--table]" >&2; exit 2; }
data=${DATA:-$PWD/data}
./fetch.sh "$data"
made=$(mktemp -d)
trap 'rm -r "$made"' EXIT
../tools/bazel.sh build //table
bazel-bin/table/table "$data" "$made"
if [ "$*" = --table ]; then
  cp "$made/tables.rt" ../src/tables.rt
  exit 0
fi
cmp "$made/tables.rt" ../src/tables.rt || { echo "error: src/tables.rt is not what table/ makes from Unicode's files" >&2; exit 1; }
../tools/bazel.sh build //:conformance
bazel-bin/conformance "$data"
