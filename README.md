# kink

Where text may be cut, for Rattle programs: into the characters that a reader sees (extended grapheme clusters), into words, into sentences, and into lines. By Unicode's UAX #29 and
UAX #14, at Unicode 18.0.0.

```rattle
use kink::{Break, clusters, line_breaks, sentences, words};

/// The first `count` characters of a text, as a reader counts them.
fn shortened(text: &str, count: usize) -> &str {
    let end = clusters(text).nth(count).map_or(text.len(), |(at, _)| at);
    text.split_at(end).0
}

/// Where a cursor at byte `at` goes to the left and to the right. `at` is 0, the text's length, or where a cluster starts.
fn moved(text: &str, at: usize) -> (usize, usize) {
    let (before, after) = text.split_at(at);
    let left = clusters(before).next_back().map_or(0, |(start, _)| start);
    let right = clusters(after).next().map_or(at, |(_, cluster)| at.saturating_add(cluster.len()));
    (left, right)
}

/// The lines of a text that is wrapped at a number of columns. A word that is wider stays whole.
fn wrapped(text: &str, columns: usize) -> Vec<String> {
    let mut lines = Vec::new();
    let (mut line, mut last) = (0, 0);
    for (at, kind) in line_breaks(text) {
        if last > line && width(line_of(text, line, at)) > columns {
            lines.push(line_of(text, line, last).to_string());
            line = last;
        }
        if kind == Break::Required {
            lines.push(line_of(text, line, at).to_string());
            line = at;
        }
        last = at;
    }
    lines
}

/// `text` from one byte to another, without the spaces and the line feed at its end.
fn line_of(text: &str, from: usize, to: usize) -> &str {
    text.split_at(to).0.split_at(from).1.trim_end()
}

fn count_words(text: &str) -> usize {
    words(text).filter(|(_, part)| part.chars().any(char::is_alphanumeric)).count()
}

/// The first sentence of a text.
fn summary(text: &str) -> &str {
    sentences(text).next().map_or("", |(_, sentence)| sentence.trim_end())
}
```

`width` is yours: kink knows no widths. The number of clusters is one for text in which each takes one column.

## Interface

```rattle
pub const UNICODE_VERSION: (u8, u8, u8);                               // (18, 0, 0)

pub fn clusters(text: &str) -> Clusters;                               // Iterator and DoubleEndedIterator of (usize, &str)
pub fn words(text: &str) -> Words;                                     // Iterator of (usize, &str)
pub fn sentences(text: &str) -> Sentences;                             // Iterator of (usize, &str)
pub fn line_breaks(text: &str) -> Vec<(usize, Break)>;                 // with LineRules::new()

pub struct ClusterBreaker;
impl ClusterBreaker {
    pub fn new() -> ClusterBreaker;
    pub fn push(&mut self, c: char) -> bool;                           // whether a cluster starts at c
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Break { Allowed, Required }

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Letters { Normal, BreakAll, KeepTogether }

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LineRules;
impl LineRules {
    pub fn new() -> LineRules;                                         // UAX #14 as it stands
    pub fn letters(self, how: Letters) -> LineRules;
    pub fn small_kana(self, may_start_a_line: bool) -> LineRules;
    pub fn southeast_asian(self, between_letters: bool) -> LineRules;
    pub fn objects(self, wrap: bool) -> LineRules;
    pub fn breaks(&self, text: &str) -> Vec<(usize, Break)>;
}
pub fn breaks_before(text: &[(char, LineRules)]) -> Vec<Option<Break>>;
```

Every text has an answer, so there are no errors. Each position is a byte of the `&str`, always between two characters.

## What each does

**`clusters`** gives each cluster with the byte where it starts: a letter with its accents, a syllable of Hangul, a flag, a family of several pictures, CR LF. It goes from both ends. To start at a
place inside a text, cut the text there, at an edge of a cluster.

**`words`** gives the words and also what stands between them, so that the parts together are the text. A part is a word if it has a letter or a digit, as in `count_words`: `can't` and `3.50` are
words, `$` and a run of spaces are not. To move by a word, go to the next part that is one. It goes forwards only: to go back, start from the line's beginning.
The number that `count_words` gives means nothing for Thai, Lao, Khmer, Myanmar, Chinese or Japanese, where it counts letters and ideographs.

**`sentences`** gives the sentences, which together are the text: the spaces after one, and the line feed, belong to it. A sentence ends after `.`, `!`, `?` and their like in any script, and at the end of a paragraph.
After a full stop it goes on if a small letter comes next, as in `etc. and`. No rule knows an abbreviation, so `Mr. Smith` is two. It goes forwards only.

**`line_breaks`** gives the places where a line may end (`Allowed`) or has to (`Required`), ascending. The spaces before a place belong to the line that ends there. `Required` comes after a line feed and its
like, and at the end of the text. So a text that ends in a line feed and one that does not both end with one such entry, and an empty text has none.

**`LineRules`** changes what UAX #14 leaves to the program:

| | `LineRules::new()` | Else |
|---|---|---|
| `letters` | `Normal`: a line may end between ideographs, and not between letters | `BreakAll`: between any two letters, digits or ideographs. Letters and digits are then taken as ideographs, so a line may also end between a letter and an opening bracket (`a` and `(b`), and after the point in a number (`1.` and `5`). `KeepTogether`: between none of them, so that Korean, say, only breaks at spaces |
| `small_kana` | `false`: a small kana, or the mark for a long one, does not start a line | `true`: it may |
| `southeast_asian` | `false`: no line ends between letters of Thai, Lao, Khmer, Myanmar and their like | `true`: one may, between any two clusters |
| `objects` | `false`: U+FFFC, which stands for a picture or the like, may part from letters but not from punctuation | `true`: a line may end on both its sides, also beside punctuation, a space or a no-break space, but not before a line feed, nor beside a character that joins, such as U+2060 |

**`breaks_before`** takes each character with rules of its own, and says for each whether a line may or must end before it. The end of the text is not among its answers.

## What to know

**Thai, Lao, Khmer and Myanmar** have no spaces between words, and finding the words takes a dictionary, which kink does not have. With `LineRules::new()` a long passage is one word that no line can hold.
`southeast_asian(true)` keeps it on the page, but lines then often end inside a word. If you have a dictionary, add its places to the list.
`words` finds no words there either: each letter, with most of its marks, is a part of its own, and `count_words` counts them all. The edge of such a part can be inside a cluster.

**A line can end inside a cluster** by UAX #14 itself, in rare mixtures, such as a picture before a Thai vowel sign (U+1F4A1 U+0E33). A terminal would then draw half a character. With any rule other than `LineRules::new()` none does,
but for one place: between a space and a mark or a joiner after it, such as U+0301 or U+200D. To UAX #14 such a mark stands alone, and a line may end before it; only UAX #29 has it in one cluster with the space.
To leave these places out and keep the rest:

```rattle
fn breaks_between_clusters(text: &str) -> Vec<(usize, Break)> {
    let mut starts = clusters(text).map(|(at, _)| at).peekable();
    let mut breaks = line_breaks(text);
    breaks.retain(|&(at, _)| {
        while starts.next_if(|&start| start < at).is_some() {}
        at == text.len() || starts.peek() == Some(&at)
    });
    breaks
}
```

**Text in pieces.** For clusters, `ClusterBreaker` takes one character at a time. For lines, cut the text after a line feed: nothing before it counts. Elsewhere a rule can look ahead over any number of marks.

**Text that is no `&str`**, such as UTF-16 or code points: `ClusterBreaker` and `breaks_before` take `char`s, and you keep your own index. For a surrogate without its partner give U+FFFD, which has the same answers.

**With unicoil**, for widths or categories: take both cans at one version of Unicode, or they may disagree on new characters. Both have `UNICODE_VERSION`.

## Limits

| | |
|---|---|
| Length of a text | None: bound what you read before you call |
| Time | Linear in the text, also in long runs of flags, marks, joiners or spaces. Measured on one machine for 25 kinds of text of 200,000 characters: clusters 0.8 to 3.6 ms, words 0.5 to 2.3 ms, sentences 0.4 to 1.9 ms, lines 3.2 to 9.5 ms |
| One step back | `next_back` reads the last cluster, and once the run of flags before it, which the iterator then remembers. A program that makes a new iterator for each step, as `moved` does, reads that run each time: to go back over a whole text, keep one |
| Memory | Clusters, words and sentences take none. Lines take 4 bytes for each character and 16 for each place in the list, up to three times that while the lists grow: at most 60 for each byte of the text. For a large file, go line by line |
| Tables | 25 KB |

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

- **Total:** every function ends and does not panic, for every input. That does not cover running out of memory. The methods that Rattle's `Iterator` has of itself and does not promise to end, such as `count`, are not among them.
- **In bounds:** every index, slice and sum.
- **`breaks_before`** gives one answer for each character, and `None` for the first.
- **Nothing beside their results:** the functions allocate, and read and write no file, clock or device (`specs/Allows.antt`). A crate that proves such a limit of itself can call them.

**Only tested:** that the answers are Unicode's, and that each position lies between two characters, so a program with proofs that cuts a text there has to check it. The repository's `conformance/` runs

- every property of every one of the 1,112,064 values of a `char`, against Unicode's files
- all 853 cases of GraphemeBreakTest.txt, forwards, backwards and by `ClusterBreaker`, all 1,944 of WordBreakTest.txt, all 512 of SentenceBreakTest.txt, and all 19,346 of LineBreakTest.txt
- 200,000 random texts, on which all ways to ask have to agree, `sentences` has to agree with a second version that reads each rule as it is written, and no `LineRules` but the first may end a line inside a cluster, unless it is after a space
- the time of 25 kinds of long text

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report
states. A program built with proofs off has only the tests.

## Standard

[UAX #29](https://www.unicode.org/reports/tr29/) for clusters (extended, not legacy), words and sentences, and [UAX #14](https://www.unicode.org/reports/tr14/) for lines, for Unicode 18.0.0, both with their default rules.

A later Unicode can change answers, mostly for code points that had no character before.

## What it does not do

- Abbreviations, after which a full stop ends no sentence.
- Words of languages that need a dictionary, Chinese and Japanese among them: each ideograph is a part of its own.
- Rules of one language, hyphenation, and the width of a character.
- Wrapping itself: `wrapped` is an example.

## Licence

Apache-2.0. The tables are made from Unicode's files, whose licence is in `NOTICE`.
