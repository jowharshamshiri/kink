# Conformance

`run.sh` fetches the files below into `data/`, makes `src/tables.rt` from them, and fails if the one in the repository differs. Then it compares kink with
the files, and fails if one answer is another. It needs an installed Rattle toolchain 0.27.376.

`run.sh --table` writes `src/tables.rt` anew.

| Program | Does |
|---|---|
| `table/` | Makes the tables |
| `src/main.rt` | Compares every property of every character, and runs the four test files. Then random texts, on which sentences are also found by a second version of the rules, and the time of long ones. It shares no code with `table/` |

`src/tables.rt` and `src/lookup.rt` here are links to those of the can.

The files are those of the [Unicode Character Database 18.0.0](https://www.unicode.org/Public/18.0.0/ucd/), and `fetch.sh` pins each by its SHA-256. They are under the
Unicode licence, which `../NOTICE` has.

| File | For |
|---|---|
| GraphemeBreakProperty.txt, WordBreakProperty.txt, SentenceBreakProperty.txt, LineBreak.txt | The property of that name |
| DerivedCoreProperties.txt | Indic_Conjunct_Break |
| emoji-data.txt | Extended_Pictographic |
| EastAsianWidth.txt, UnicodeData.txt | What the line rules ask besides: wide characters, opening and closing quotation marks, marks, and pictures without a character yet |
| GraphemeBreakTest.txt | 853 cases |
| WordBreakTest.txt | 1,944 cases |
| SentenceBreakTest.txt | 512 cases |
| LineBreakTest.txt | 19,346 cases |

No case is left out.
