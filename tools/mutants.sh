#!/bin/bash
# Copyright 2026 The kink contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that kink's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for
# it fails, or for a table that conformance/ finds what is named for it wrong. The copies are packages of one build, which runs
# JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. DATA names the folder with Unicode's
# files, as for conformance/run.sh. The tests run with proofs off, since no contract says what Unicode has.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
data=${DATA:-$root/conformance/data}
"$root/conformance/fetch.sh" "$data"
data=$(realpath "$data")
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
finders=()

is_wanted() { [ "$only" = "  " ] || [[ $only == *" $1 "* ]]; }

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# conformance NAME: the program of conformance/ for the copy.
conformance() {
  mkdir -p "$work/$1/conformance/src"
  cp "$root/conformance/src/main.rt" "$work/$1/conformance/src/"
  ln -s ../../src/tables.rt ../../src/lookup.rt "$work/$1/conformance/src/"
  sed -E "s/^rattle_binary\($/&\n    proved = False,/; s|@kink//:kink|//$1:kink|" "$root/conformance/BUILD.bazel" \
    > "$work/$1/conformance/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  is_wanted "$name" || return 0
  names+=("$name")
  finders+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

# table TABLE WRONG: two copies, in each of which one entry of the table differs: the third (or the last, if there are fewer) and
# the last. An integer differs by one, the last character of a text in one bit, and a name is another of the same table.
# conformance/ has to find what the pattern WRONG matches.
table() {
  local table=$1 wrong=$2 place name
  for place in third last; do
    name=${table,,}
    name=table-${name//_/-}-$place
    is_wanted "$name" || continue
    names+=("$name")
    finders+=("conformance:$wrong")
    copy "$name"
    conformance "$name"
    awk -v table="$table" -v place="$place" '
      function other(entry,    digits, bit) {
        if (entry ~ /^-?[0-9]+$/) return entry > 0 ? entry - 1 : entry + 1
        if (match(entry, /[0-9a-f]\}[^{]*$/)) {
          digits = "0123456789abcdef"
          bit = index(digits, substr(entry, RSTART, 1)) - 1
          return substr(entry, 1, RSTART - 1) substr(digits, (bit % 2 == 0 ? bit + 1 : bit - 1) + 1, 1) substr(entry, RSTART + 1)
        }
        if (entry ~ /^&/) return "&[Script::Unknown]"
        return ""
      }
      $0 ~ "^pub static " table ": " { inside = 1; print; next }
      inside && /^\];/ {
        # Commas inside brackets do not part entries.
        count = 0; depth = 0; entry = ""
        for (i = 1; i <= length(body); i++) {
          c = substr(body, i, 1)
          if (c == "[") depth++
          if (c == "]") depth--
          if (c == "," && depth == 0) { entries[++count] = entry; entry = "" } else if (c != " " || depth > 0) entry = entry c
        }
        chosen = place == "last" || count < 3 ? count : 3
        changed = other(entries[chosen])
        if (changed == "") for (i = 1; i <= count && changed == ""; i++) if (entries[i] != entries[chosen]) changed = entries[i]
        entries[chosen] = changed
        for (i = 1; i <= count; i++) print "    " entries[i] ","
        inside = 0; done = 1; print; next
      }
      inside { body = body $0; next }
      { print }
      END { exit !done }' "$root/src/tables.rt" > "$work/$name/src/tables.rt" ||
      { echo "error: src/tables.rt has no table $table" >&2; exit 1; }
    ! cmp -s "$root/src/tables.rt" "$work/$name/src/tables.rt" || { echo "error: $name changes nothing" >&2; exit 1; }
  done
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken
conformance unbroken

# The table.
table RECORD_TOP '.*'
table RECORD_MIDDLE '.*'
table RECORD_LEAF '.*'
table RECORD_CLUSTER 'Grapheme_Cluster_Break'
table RECORD_CONJUNCT 'Indic_Conjunct_Break'
table RECORD_PICTURE 'Extended_Pictographic'
table RECORD_WORD 'Word_Break'
table RECORD_SENTENCE 'Sentence_Break'
table RECORD_LINE 'Line_Break'
table RECORD_FLAGS 'other properties'

# Clusters follow the rules.
mutant page clusters_follow_the_rules lookup.rt 'code / 512' 'code / 1024'
mutant cell clusters_follow_the_rules lookup.rt 'code / 16 % 32' 'code / 16 % 16'
mutant gb3 clusters_follow_the_rules cluster.rt 'if before == CR && next == LF {' 'if false {'
mutant gb4 clusters_follow_the_rules cluster.rt 'before == CR || before == LF || before == CONTROL || next == CR' 'next == CR'
mutant gb5 clusters_follow_the_rules cluster.rt 'next == CR || next == LF || next == CONTROL {' 'next == CR || next == LF {'
mutant gb6 clusters_follow_the_rules cluster.rt 'if before == L && (next == L || next == V || next == LV || next == LVT)' 'if before == L && (next == L || next == V || next == LV)'
mutant gb7 clusters_follow_the_rules cluster.rt '(before == LV || before == V)' 'before == LV'
mutant gb8 clusters_follow_the_rules cluster.rt '(before == LVT || before == T)' 'before == LVT'
mutant gb9 clusters_follow_the_rules cluster.rt 'next == EXTEND || next == ZWJ ||' 'next == EXTEND ||'
mutant gb9a clusters_follow_the_rules cluster.rt ' || next == SPACING_MARK' ''
mutant gb9b clusters_follow_the_rules cluster.rt ' || before == PREPEND' ''

# A conjunct is one cluster.
mutant gb9c a_conjunct_is_one_cluster cluster.rt 'if c.conjunct() == conjunct::CONSONANT {' 'if false {'
mutant gb9c-extend a_conjunct_is_one_cluster cluster.rt ' || c.conjunct() == conjunct::EXTEND' ''
mutant gb9c-no-linker a_conjunct_is_one_cluster cluster.rt 'Pair::ByConjunct => self.has_linker' 'Pair::ByConjunct => true'
mutant gb9c-forgets a_conjunct_is_one_cluster cluster.rt '(self.has_linker || record.conjunct() == conjunct::LINKER)' 'record.conjunct() == conjunct::LINKER'
mutant gb9c-keeps a_conjunct_is_one_cluster cluster.rt 'is_in_conjunct(record) && (self' '(self'
mutant gb9c-back a_conjunct_is_one_cluster cluster.rt '        if !is_in_conjunct(record) {
            return false;
        }
' ''

# Pictures join.
mutant gb11 pictures_join cluster.rt 'if before == ZWJ && c.is_picture() {' 'if false {'
mutant gb11-any pictures_join cluster.rt 'Pair::ByPicture => self.had_picture' 'Pair::ByPicture => true'
mutant gb11-marks pictures_join cluster.rt 'record.is_picture() || class == EXTEND && self.has_picture' 'record.is_picture()'
mutant gb11-back pictures_join cluster.rt '        if record.cluster() != EXTEND {
            return false;
        }
' ''
mutant gb11-back-marks pictures_join cluster.rt 'if record.cluster() != EXTEND {' 'if true {'

# Flags are pairs.
mutant gb12 flags_are_pairs cluster.rt 'if before == FLAG && next == FLAG {' 'if false {'
mutant gb12-any flags_are_pairs cluster.rt 'Pair::ByFlags => self.is_odd' 'Pair::ByFlags => true'
mutant gb12-start flags_are_pairs cluster.rt 'class == FLAG && !self.is_odd' '!self.is_odd'
mutant gb12-back flags_are_pairs cluster.rt 'if Record::of(c).cluster() != FLAG {
            return is_odd;' 'if Record::of(c).cluster() != FLAG {
            return false;'
mutant gb12-remembered flags_are_pairs cluster.rt 'if c.cluster() == FLAG => Some(!odd)' 'if c.cluster() == FLAG => Some(odd)'
mutant place flags_are_pairs cluster.rt 'self.at = at.saturating_add(cluster.len());' 'self.at = at;'
mutant place-back flags_are_pairs cluster.rt 'Some((self.at.saturating_add(start), cluster))' 'Some((start, cluster))'

# Words follow the rules.
mutant wb3 words_follow_the_rules word.rt 'if last == CR && class == LF {' 'if false {'
mutant wb3a words_follow_the_rules word.rt 'if is_line_end(last) {' 'if false {'
mutant wb3c words_follow_the_rules word.rt 'last == ZWJ && record.is_picture() || ' ''
mutant wb3d words_follow_the_rules word.rt ' || last == SPACE && class == SPACE' ''
mutant wb4-extend words_follow_the_rules word.rt 'class == EXTEND || class == FORMAT ||' 'class == FORMAT ||'
mutant wb4-format words_follow_the_rules word.rt 'class == EXTEND || class == FORMAT ||' 'class == EXTEND ||'
mutant wb4-joiner words_follow_the_rules word.rt 'class == FORMAT || class == ZWJ' 'class == FORMAT'
mutant wb4-ahead words_follow_the_rules word.rt '        if !is_ignored(class) {
            return class;
        }' '        if true {
            return class;
        }'
mutant wb5-hebrew words_follow_the_rules word.rt 'class == LETTER || class == HEBREW_LETTER' 'class == LETTER'
mutant wb6 words_follow_the_rules word.rt 'if is_letter(before) && is_between(next, true) && is_letter(first_class(left))' 'if false'
mutant wb6-ahead words_follow_the_rules word.rt 'is_between(next, true) && is_letter(first_class(left))' 'is_between(next, true)'
mutant wb6-colon words_follow_the_rules word.rt '(if letters { MID_LETTER } else { MID_NUM })' 'MID_NUM'
mutant wb6-comma words_follow_the_rules word.rt '(if letters { MID_LETTER } else { MID_NUM })' 'MID_LETTER'
mutant wb6-quote words_follow_the_rules word.rt 'class == MID_NUM_LET || class == SINGLE_QUOTE ||' 'class == MID_NUM_LET ||'
mutant wb6-stop words_follow_the_rules word.rt 'class == MID_NUM_LET || class == SINGLE_QUOTE ||' 'class == SINGLE_QUOTE ||'
mutant wb7 words_follow_the_rules word.rt 'let next = if is_promised { Next::Joined } else { joint(before, class, chars.as_str(), is_odd) };' 'let next = joint(before, class, chars.as_str(), is_odd);'
mutant wb7a words_follow_the_rules word.rt 'if before == HEBREW_LETTER && next == SINGLE_QUOTE {' 'if false {'
mutant wb7b words_follow_the_rules word.rt 'before == HEBREW_LETTER && next == DOUBLE_QUOTE && first_class(left) == HEBREW_LETTER' 'false'
mutant wb8 words_follow_the_rules word.rt 'let is_word = is_letter(before) || before == NUMERIC;' 'let is_word = is_letter(before);'
mutant wb9 words_follow_the_rules word.rt 'let goes_on = is_letter(next) || next == NUMERIC;' 'let goes_on = is_letter(next);'
mutant wb12 words_follow_the_rules word.rt 'before == NUMERIC && is_between(next, false) && first_class(left) == NUMERIC' 'false'
mutant wb13 words_follow_the_rules word.rt ' || before == KATAKANA && next == KATAKANA' ''
mutant wb13a words_follow_the_rules word.rt 'is_word || before == KATAKANA || before == EXTEND_NUM_LET' 'is_word || before == EXTEND_NUM_LET'
mutant wb13b words_follow_the_rules word.rt 'before == EXTEND_NUM_LET && (goes_on || next == KATAKANA)' 'before == EXTEND_NUM_LET && goes_on'
mutant wb15 words_follow_the_rules word.rt 'before == FLAG && next == FLAG && is_odd' 'false'
mutant wb16 words_follow_the_rules word.rt 'before == FLAG && next == FLAG && is_odd' 'before == FLAG && next == FLAG'

# Sentences follow the rules.
mutant sb3 sentences_follow_the_rules sentence.rt 'if end.before == CR && class == LF {' 'if false {'
mutant sb4 sentences_follow_the_rules sentence.rt '        if is_paragraph_end(end.before) {' '        if false {'
mutant sb4-sep sentences_follow_the_rules sentence.rt 'class == SEP || class == CR || class == LF' 'class == CR || class == LF'
mutant sb4-cr sentences_follow_the_rules sentence.rt 'class == SEP || class == CR || class == LF' 'class == SEP || class == LF'
mutant sb4-lf sentences_follow_the_rules sentence.rt 'class == SEP || class == CR || class == LF' 'class == SEP || class == CR'
mutant sb5 sentences_follow_the_rules sentence.rt '        if !is_ignored(class) {' '        if true {'
mutant sb5-format sentences_follow_the_rules sentence.rt 'class == EXTEND || class == FORMAT' 'class == EXTEND'
mutant sb6 sentences_follow_the_rules sentence.rt '(class == NUMERIC || self.is_after_letter && class == UPPER)' '(self.is_after_letter && class == UPPER)'
mutant sb6-right sentences_follow_the_rules sentence.rt 'if self.is_stop && self.since == Since::Terminator &&' 'if self.is_stop &&'
mutant sb6-stop sentences_follow_the_rules sentence.rt 'if self.is_stop && self.since == Since::Terminator &&' 'if self.since == Since::Terminator &&'
mutant sb7 sentences_follow_the_rules sentence.rt '(class == NUMERIC || self.is_after_letter && class == UPPER)' 'class == NUMERIC'
mutant sb7-letter sentences_follow_the_rules sentence.rt 'self.is_after_letter && class == UPPER' 'class == UPPER'
mutant sb7-capital sentences_follow_the_rules sentence.rt 'self.before == UPPER || self.before == LOWER' 'self.before == LOWER'
mutant sb8 sentences_follow_the_rules sentence.rt 'self.is_stop && is_small_ahead(class, left)' 'false'
mutant sb8-stop sentences_follow_the_rules sentence.rt 'self.is_stop && is_small_ahead(class, left)' 'is_small_ahead(class, left)'
mutant sb8-ahead sentences_follow_the_rules sentence.rt 'self.is_stop && is_small_ahead(class, left)' 'self.is_stop && class == LOWER'
mutant sb8-other sentences_follow_the_rules sentence.rt 'class == O_LETTER || class == UPPER ||' 'class == UPPER ||'
mutant sb8-capital sentences_follow_the_rules sentence.rt 'class == O_LETTER || class == UPPER ||' 'class == O_LETTER ||'
mutant sb8-paragraph sentences_follow_the_rules sentence.rt 'class == UPPER || is_paragraph_end(class) ||' 'class == UPPER ||'
mutant sb8-terminator sentences_follow_the_rules sentence.rt 'is_paragraph_end(class) || is_terminator(class)
}' 'is_paragraph_end(class)
}'
mutant sb8a sentences_follow_the_rules sentence.rt 'if class == S_CONTINUE || is_terminator(class) ||' 'if is_terminator(class) ||'
mutant sb8a-terminator sentences_follow_the_rules sentence.rt 'if class == S_CONTINUE || is_terminator(class) ||' 'if class == S_CONTINUE ||'
mutant sb9 sentences_follow_the_rules sentence.rt ' || class == CLOSE && self.since != Since::Space {' ' {'
mutant sb9-space sentences_follow_the_rules sentence.rt 'class == CLOSE && self.since != Since::Space' 'class == CLOSE'
mutant sb9-again sentences_follow_the_rules sentence.rt 'self.since == Since::Terminator || self.since == Since::Close;' 'self.since == Since::Terminator;'
mutant sb10 sentences_follow_the_rules sentence.rt '|| class == SP || is_paragraph_end(class) ||' '|| is_paragraph_end(class) ||'
mutant sb10-paragraph sentences_follow_the_rules sentence.rt '|| class == SP || is_paragraph_end(class) ||' '|| class == SP ||'
mutant sb11-space sentences_follow_the_rules sentence.rt 'class == SP && self.since != Since::Nowhere' 'false'
mutant sb998 sentences_follow_the_rules sentence.rt 'if self.since == Since::Nowhere {' 'if false {'

# Lines end at spaces and line feeds.
mutant lb3 lines_end_at_spaces_and_line_feeds line.rt 'out.push((text.len(), Break::Required));' ''
mutant lb3-empty lines_end_at_spaces_and_line_feeds line.rt 'if text.len() > 0 {' 'if true {'
mutant lb4 lines_end_at_spaces_and_line_feeds line.rt 'if oa == BK {' 'if false {'
mutant lb5-crlf lines_end_at_spaces_and_line_feeds line.rt 'if oa == CR && ob == LF {' 'if false {'
mutant lb5 lines_end_at_spaces_and_line_feeds line.rt 'if oa == CR || oa == LF || oa == NL {' 'if oa == CR || oa == LF {'
mutant lb6 lines_end_at_spaces_and_line_feeds line.rt 'if is_one_of(ob, &[BK, CR, LF, NL]) {' 'if false {'
mutant lb7 lines_end_at_spaces_and_line_feeds line.rt 'if !self.has(i, ATTACHED) && (b == SP || b == ZW) {' 'if !self.has(i, ATTACHED) && b == ZW {'
mutant lb8 lines_end_at_spaces_and_line_feeds line.rt 'if self.units[j].class == ZW {' 'if false {'
mutant lb8a lines_end_at_spaces_and_line_feeds line.rt 'if oa == ZWJ || self.has(i, ATTACHED) {' 'if self.has(i, ATTACHED) {'
mutant lb9 lines_end_at_spaces_and_line_feeds line.rt 'if oa == ZWJ || self.has(i, ATTACHED) {' 'if oa == ZWJ {'
mutant lb9-base lines_end_at_spaces_and_line_feeds line.rt '!is_one_of(base.class, &[BK, CR, LF, NL, SP, ZW])' 'true'
mutant lb10 lines_end_at_spaces_and_line_feeds line.rt '            class = AL;
            flags = 0;' '            class = ID;
            flags = 0;'
mutant lb11 lines_end_at_spaces_and_line_feeds line.rt 'if a == WJ || b == WJ || a == GL {' 'if a == WJ || a == GL {'
mutant lb12 lines_end_at_spaces_and_line_feeds line.rt 'if a == WJ || b == WJ || a == GL {' 'if a == WJ || b == WJ {'
mutant lb12a lines_end_at_spaces_and_line_feeds line.rt 'if b == GL && !is_one_of(a, &[SP, HY, HH]) {' 'if b == GL {'

# Lines keep punctuation.
mutant lb13 lines_keep_punctuation line.rt '&[CL, CP, EX, SY]' '&[CL, CP, SY]'
mutant lb14 lines_keep_punctuation line.rt 'if spaced_class == Some(OP) {' 'if false {'
mutant lb15a lines_keep_punctuation line.rt 'if self.units[j].class == QU && self.flag(j, OPENING) {' 'if false {'
mutant lb15a-any lines_keep_punctuation line.rt 'if is_one_of(c, &[BK, CR, LF, NL, OP, QU, GL, SP, ZW]) {' 'if true {'
mutant lb15b lines_keep_punctuation line.rt 'if b == QU && self.flag(i, CLOSING) {' 'if false {'
mutant lb15b-any lines_keep_punctuation line.rt 'if is_one_of(c, &[SP, GL, WJ, CL, QU, CP, EX, IS, SY, BK, CR, LF, NL, ZW]) {' 'if true {'
mutant lb15c lines_keep_punctuation line.rt 'if a == SP && b == IS && next_class == Some(NU) {' 'if false {'
mutant lb15d lines_keep_punctuation line.rt '        if b == IS {' '        if false {'
mutant lb16 lines_keep_punctuation line.rt '(spaced_class == Some(CL) || spaced_class == Some(CP))' 'spaced_class == Some(CL)'
mutant lb17 lines_keep_punctuation line.rt 'if b == B2 && spaced_class == Some(B2) {' 'if false {'
mutant lb19 lines_keep_punctuation line.rt 'if b == QU && !self.flag(i, OPENING) {' 'if false {'
mutant lb19-after lines_keep_punctuation line.rt 'if a == QU && !self.flag(i - 1, CLOSING) {' 'if false {'
mutant lb19a-before lines_keep_punctuation line.rt 'if b == QU && !self.flag(i - 1, EAST_ASIAN) {' 'if false {'
mutant lb19a-next lines_keep_punctuation line.rt 'if b == QU && (!self.flag(next, EAST_ASIAN)) {' 'if false {'
mutant lb19a-after lines_keep_punctuation line.rt 'if a == QU && !self.flag(i, EAST_ASIAN) {' 'if false {'
mutant lb19a-previous lines_keep_punctuation line.rt 'if s == 0 || !self.flag(s - 1, EAST_ASIAN) {' 'if s == 0 {'

# Lines end at hyphens and objects.
mutant lb20 lines_end_at_hyphens_and_objects line.rt 'if a == CB || b == CB {' 'if a == CB {'
mutant lb20a lines_end_at_hyphens_and_objects line.rt 'if (a == HY || a == HH) && (b == AL || b == HL) {' 'if false {'
mutant lb20a-any lines_end_at_hyphens_and_objects line.rt 'if is_one_of(c, &[BK, CR, LF, NL, SP, ZW, CB, GL]) {' 'if true {'
mutant lb21 lines_end_at_hyphens_and_objects line.rt '&[BA, HH, HY, NS]' '&[BA, HH, NS]'
mutant lb21-before lines_end_at_hyphens_and_objects line.rt ' || a == BB {' ' {'
mutant lb21a lines_end_at_hyphens_and_objects line.rt 'b != HL && self.class_before(i - 1) == Some(HL)' 'false'
mutant lb21a-hebrew lines_end_at_hyphens_and_objects line.rt 'b != HL && self.class_before(i - 1) == Some(HL)' 'self.class_before(i - 1) == Some(HL)'
mutant lb21b lines_end_at_hyphens_and_objects line.rt 'if a == SY && b == HL {' 'if false {'
mutant lb22 lines_end_at_hyphens_and_objects line.rt 'if b == IN {' 'if false {'

# Lines keep numbers.
mutant lb23 lines_keep_numbers line.rt '((a == AL || a == HL) && b == NU)' '(a == HL && b == NU)'
mutant lb23a lines_keep_numbers line.rt '(a == PR && is_one_of(b, &[ID, EB, EM]))' 'false'
mutant lb23a-after lines_keep_numbers line.rt '(is_one_of(a, &[ID, EB, EM]) && b == PO)' 'false'
mutant lb24 lines_keep_numbers line.rt '((a == PR || a == PO) && (b == AL || b == HL))' '(a == PO && (b == AL || b == HL))'
mutant lb25-bracket lines_keep_numbers line.rt '(a == CL || a == CP) && self.number_before' 'a == CL && self.number_before'
mutant lb25-any-bracket lines_keep_numbers line.rt '(a == CL || a == CP) && self.number_before(self.start(i - 1))' '(a == CL || a == CP)'
mutant lb25-commas lines_keep_numbers line.rt 'if class != SY && class != IS {' 'if class != SY {'
mutant lb25-open lines_keep_numbers line.rt 'if next_class == Some(NU) {
                    return None;' 'if false {
                    return None;'
mutant lb25-open-stop lines_keep_numbers line.rt 'if next_class == Some(IS) && self.at(self.after(next)) == Some(NU) {' 'if false {'
mutant lb25-hyphen lines_keep_numbers line.rt 'if (a == HY || a == IS) && b == NU {' 'if a == IS && b == NU {'
mutant lb25-stop lines_keep_numbers line.rt 'if (a == HY || a == IS) && b == NU {' 'if a == HY && b == NU {'
mutant lb25-number lines_keep_numbers line.rt 'if b == NU && self.number_before(i) {' 'if false {'

# Lines keep syllables.
mutant lb26-l lines_keep_syllables line.rt 'a == JL && is_one_of(b, &[JL, JV, H2, H3])' 'a == JL && is_one_of(b, &[JL, JV, H2])'
mutant lb26-v lines_keep_syllables line.rt '((a == JV || a == H2) &&' '(a == H2 &&'
mutant lb26-t lines_keep_syllables line.rt '((a == JT || a == H3) &&' '(a == JT &&'
mutant lb27 lines_keep_syllables line.rt '(is_one_of(a, &[JL, JV, JT, H2, H3]) && b == PO)' 'false'
mutant lb27-before lines_keep_syllables line.rt '(a == PR && is_one_of(b, &[JL, JV, JT, H2, H3]))' 'false'
mutant lb28 lines_keep_syllables line.rt 'if (a == AL || a == HL) && (b == AL || b == HL) {
            return None;' 'if a == HL && (b == AL || b == HL) {
            return None;'
mutant lb28a-first lines_keep_syllables line.rt 'if a == AP && self.aksara_base(i) {' 'if false {'
mutant lb28a-second lines_keep_syllables line.rt 'if self.aksara_base(i - 1) && (b == VF || b == VI) {' 'if false {'
mutant lb28a-third lines_keep_syllables line.rt 'if a == VI && self.aksara_or_circle(i) {' 'if false {'
mutant lb28a-third-any lines_keep_syllables line.rt 'if s > 0 && self.aksara_base(s - 1) {' 'if true {'
mutant lb28a-fourth lines_keep_syllables line.rt 'if self.aksara_base(i - 1) && self.aksara_base(i) && next_class == Some(VF) {' 'if false {'
mutant lb28a-circle lines_keep_syllables line.rt 'self.at(i) == Some(AS) || self.flag(i, DOTTED_CIRCLE)' 'self.at(i) == Some(AS)'

# Lines keep brackets flags and pictures.
mutant lb29 lines_keep_brackets_flags_and_pictures line.rt 'if a == IS && (b == AL || b == HL) {' 'if false {'
mutant lb30 lines_keep_brackets_flags_and_pictures line.rt 'b == OP && !self.flag(i, EAST_ASIAN)' 'false'
mutant lb30-wide lines_keep_brackets_flags_and_pictures line.rt 'b == OP && !self.flag(i, EAST_ASIAN)' 'b == OP'
mutant lb30-close lines_keep_brackets_flags_and_pictures line.rt 'if a == CP && !self.flag(i - 1, EAST_ASIAN) && ' 'if false && '
mutant lb30a lines_keep_brackets_flags_and_pictures line.rt 'if a == RI && b == RI && self.has(i - 1, ODD_FLAG) {' 'if false {'
mutant lb30a-any lines_keep_brackets_flags_and_pictures line.rt 'if a == RI && b == RI && self.has(i - 1, ODD_FLAG) {' 'if a == RI && b == RI {'
mutant lb30a-marks lines_keep_brackets_flags_and_pictures line.rt 'ATTACHED | base.state & ODD_FLAG' 'ATTACHED'
mutant lb30a-run lines_keep_brackets_flags_and_pictures line.rt 'base.class == RI && base.state & ODD_FLAG != 0' 'base.state & ODD_FLAG != 0 && false'
mutant lb30b lines_keep_brackets_flags_and_pictures line.rt '(a == EB || self' '(self'
mutant lb30b-unassigned lines_keep_brackets_flags_and_pictures line.rt ' || self.flag(i - 1, UNASSIGNED_PICTURE)' ''

# A caller chooses where letters part.
mutant all a_caller_chooses_where_letters_part line.rt '(class == AL || class == HL || class == NU)' '(class == AL || class == HL)'
mutant together a_caller_chooses_where_letters_part line.rt 'if self.has(i - 1, KEEP) && ' 'if false && '
mutant together-side a_caller_chooses_where_letters_part line.rt 'if self.has(i - 1, KEEP) && ' 'if self.has(i, KEEP) && '
mutant together-syllables a_caller_chooses_where_letters_part line.rt '&[NU, AL, HL, ID, H2, H3, JL, JV, JT]' '&[NU, AL, HL, ID]'
mutant together-any a_caller_chooses_where_letters_part line.rt 'is_letter(self.units[i - 1].class) && is_letter(self.units[i].class)' 'is_letter(self.units[i].class)'
mutant inside a_caller_chooses_where_letters_part line.rt 'if self.has(i, INSIDE) {' 'if false {'
mutant inside-space a_line_ends_after_a_space_whatever_the_rules line.rt ' && !is_after_space && ' ' && '

# A caller chooses for kana and southeast asia.
mutant kana a_caller_chooses_for_kana_and_southeast_asia line.rt 'if rules.small_kana { ID } else { NS }' 'NS'
mutant kana-always a_caller_chooses_for_kana_and_southeast_asia line.rt 'if rules.small_kana { ID } else { NS }' 'ID'
mutant southeast a_caller_chooses_for_kana_and_southeast_asia line.rt 'if rules.southeast_asian {' 'if false {'
mutant southeast-always a_caller_chooses_for_kana_and_southeast_asia line.rt 'if rules.southeast_asian {' 'if true {'
mutant southeast-together a_caller_chooses_for_kana_and_southeast_asia line.rt '            && !self.flag(i - 1, SOUTHEAST_ASIAN) && !self.flag(i, SOUTHEAST_ASIAN)
' ''
mutant southeast-flag a_caller_chooses_for_kana_and_southeast_asia line.rt 'flags = flags & !SOUTHEAST_ASIAN;' ''

# A line wraps at an object.
mutant object a_line_wraps_at_an_object line.rt 'if found == None && self.wraps_at_object(i) {' 'if false {'
mutant object-always a_line_wraps_at_an_object line.rt 'self.units[i].original == CB && self.has(i, OBJECT)' 'self.units[i].original == CB'
mutant object-before a_line_wraps_at_an_object line.rt ' || (self.is_object(i) && self.lets_wrap(base))' ''
mutant object-after a_line_wraps_at_an_object line.rt '(self.is_object(base) && self.lets_wrap(i)) || ' ''
mutant object-mark a_line_wraps_at_an_object line.rt 'if self.has(i, ATTACHED) || self.units[i - 1].original == ZWJ {' 'if self.units[i - 1].original == ZWJ {'
mutant object-joiner a_line_wraps_at_an_object line.rt 'if self.has(i, ATTACHED) || self.units[i - 1].original == ZWJ {' 'if self.has(i, ATTACHED) {'
mutant object-no-break a_line_wraps_at_an_object line.rt 'self.flag(i, NO_BREAK_SPACE) || ' ''
mutant object-glue a_line_wraps_at_an_object line.rt '&[GL, WJ, ZWJ, BK, CR, LF, NL]' '&[WJ, ZWJ, BK, CR, LF, NL]'
mutant object-word-joiner a_line_wraps_at_an_object line.rt '&[GL, WJ, ZWJ, BK, CR, LF, NL]' '&[GL, ZWJ, BK, CR, LF, NL]'
mutant object-line-feed a_line_wraps_at_an_object line.rt '&[GL, WJ, ZWJ, BK, CR, LF, NL]' '&[GL, WJ, ZWJ]'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/kink_test/test.log"; }

# Bazel's status is 3 when only tests fail. A broken table may fail no test, and with those alone the status can be 0.
[ "$status" = 3 ] || [ "$status" = 0 ] || { echo "error: the build ended with $status: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:kink_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

# The conformance program of each copy that has one, JOBS at a time.
for package in "$work"/*/conformance; do basename "$(dirname "$package")"; done |
  xargs -P "${JOBS:-4}" -I '{}' sh -c "'$work/bazel-bin/{}/conformance/conformance' '$data' > '$work/{}/conformance.log' 2>&1 || true"
grep -x 'all are right' "$work/unbroken/conformance.log" > /dev/null ||
  { echo "error: conformance/ finds something wrong in the code as it is: see $work/unbroken/conformance.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  finder=${finders[i]}
  if [[ $finder == conformance:* ]]; then
    if grep -E "^wrong +[0-9]+ of +[0-9]+ (${finder#conformance:})\$" "$work/$name/conformance.log" > /dev/null; then
      echo "found   $name: conformance/ finds it"
    else
      echo "MISSED  $name: see $work/$name/conformance.log"
      missed=1
    fi
  elif grep -E "$finder.*(FAILED|failed)|(FAILED|failed).*$finder" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $finder fails"
  else
    echo "MISSED  $name: the test $finder does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
