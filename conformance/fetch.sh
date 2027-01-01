#!/bin/bash
# Copyright 2026 The kink contributors
# SPDX-License-Identifier: Apache-2.0

# Puts the files of the Unicode Character Database 18.0.0 that this folder's programs read in FOLDER, each checked against
# its SHA-256:
#
#   conformance/fetch.sh FOLDER

set -euo pipefail
[ $# = 1 ] || { echo "usage: $0 FOLDER" >&2; exit 2; }
mkdir -p "$1"
cd "$1"

# fetch SHA256 PATH: a file that is there already is checked and kept.
fetch() {
  local file=${2##*/}
  if [ ! -f "$file" ]; then
    curl --fail --silent --show-error --location --output "$file.part" "https://www.unicode.org/Public/18.0.0/ucd/$2"
    echo "$1  $file.part" | sha256sum --check --quiet
    mv "$file.part" "$file"
  fi
  echo "$1  $file" | sha256sum --check --quiet
}

fetch 0736451de439ae7baf1425136617da495e09ee5afbe6e394374db7009ea08950 UnicodeData.txt
fetch 09c928886a178fcafd93c29e4bd59073a058e5a100b716d425cb563ab50f68c9 DerivedCoreProperties.txt
fetch a0cf29eacd00cfcaec4381c6b7c281685f18dbb4e7ff82b4076ccb342ca839aa EastAsianWidth.txt
fetch ae8cf1970c73f3f1a12d77852df96c4b2b1723ca8b388e36bb5739250c6849de LineBreak.txt
fetch 80d00f8e616a0ef27fd6b8de3b758c06383b5d917e2977709578e68baf733bf1 emoji/emoji-data.txt
fetch 0839dcb79e4ac639ecd538b1abf7c9d22e3f9dd265b7e182d33627aa4d75b45a auxiliary/GraphemeBreakProperty.txt
fetch 8dbfa17063e11084201f33c3e76d485d3b9166930c71db8e39ed1c9234171aec auxiliary/WordBreakProperty.txt
fetch 0ac10c9d6dca3b33ac695ff0968f26356465a51626950c463b3dce8fa07e61cc auxiliary/SentenceBreakProperty.txt
fetch b0cf047ee94485bbdc846de2b902f5f8a815f6b674f9d04223cddadd91c9df31 auxiliary/GraphemeBreakTest.txt
fetch 3dd70c071781276067c680d87303f60434adce7b067bd063194af374edad86a5 auxiliary/WordBreakTest.txt
fetch 84ca7516e7bd1203ab7e8d888ae77f0a0af0a254d10e09a2847000588848885c auxiliary/SentenceBreakTest.txt
fetch fd9ff9eca411080085b41471bba79ae19d9db2e16924f9770b8509f1affd3f95 auxiliary/LineBreakTest.txt
