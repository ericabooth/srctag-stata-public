# srctag + srcfind

Stamp Stata variables with characteristics (metadata stored with the data)
that record each variable's source lineage and its category (for example a
survey construct, an origin, or a topic), and search these tags
in memory or across a whole folder of `.dta` files. The simplest question
in applied work is often the hardest to answer on the spot: *where did
this number come from?* `srctag` writes the answer into each variable's
characteristics, the metadata slot that Stata saves with the dataset and
keeps through every later `merge` and `append`. `srcfind` reads it
back on demand.

Companion package to *Applied Program Evaluation Using Stata*
(Booth & Teas).

## Install

```stata
ssc install srctag
```

To install the development version from this repository instead:

```stata
net install srctag, from("https://raw.githubusercontent.com/ericabooth/srctag-stata-public/main/") replace
```

Requires Stata 16.0 or newer. One install provides both commands.


<img width="2400" height="1260" alt="projectbuilder and srctag" src="assets/projectbuilder_srctag_suite.png" />

## Quick start

```stata
sysuse auto, clear

* stamp the sources once, at import
srctag price mpg, source(dealer file 2026) vintage(2026-07)
srctag headroom, agency(TWC) dataset(wage ledger) url(https://example.gov/twc)

* months later: which variables came from the dealer file?
srcfind dealer
*   price           dealer file 2026 (2026-07)
*   mpg             dealer file 2026 (2026-07)

* everything known about one variable, clickable
srctag show headroom

* which variables has nobody tagged yet?
srcfind , untagged

* search a whole warehouse folder without loading the data
srcfind TWC, dir("warehouse")

* fingerprint the data the tags describe; catch staleness later
srctag sign
srctag verify        // errors 459 if the data changed since signing

* let a reviewer correct the tags themselves, then fold the edits back in
srcfind , all saving("lineage.dta", replace) noreport
* ... reviewer edits lineage.dta ...
srctag apply using "lineage.dta", replace
```

## What each command does

**srctag** writes tags: `source()`, `vintage()`, `notes()` (the simple
schema) and `agency()`, `dataset()`, `url()`, `category()`,
`key()/value()` (the structured `src_*` schema). It refuses to *change*
an existing tag without `replace` (identical restamps are no-ops, so
tagging do-files rerun cleanly), keeps a manifest of every source in
`_dta[sources]`, and its `sign`/`verify` pair stores a `datasignature`
fingerprint so tags describing since-changed data are caught instead of
trusted.

**srcfind** searches both schemas at once: case-insensitive
contains-match by default, `exact`/`wildcard`/`casesensitive` modes,
`char()` to restrict to one field, `all` to list every tagged variable,
`untagged` to audit for missing tags, `not` to invert, `dir(folder)` to
scan a warehouse (each file opens first-observation-only in a scratch
frame, so nothing in memory is disturbed), `local()` to pass the matching
varlist to your next command, and `saving()` to export the matching
variables' tags as a machine-readable dataset. A variable whose only tag is
`notes()` counts as untagged; `char(source_notes)` finds it. `srcfind tags`
and `srcfind values` browse the tagging vocabulary a file already uses.

## The ecosystem: how these packages work together

None of these is required (srctag/srcfind need only Stata 16), but each
connection extends what you can do with the tags.

| Package | Connection | Install |
|---|---|---|
| **projectbuilder** | Its generated `300_labels.do` (the labeling stage of the numbered pipeline) is where tagging belongs: by then the raw files are identified, the analytic file is built, and the do-file already contains a commented `srctag` block. `projectbuilder check` (projectbuilder 2.1.0 or newer) reports whether srctag/srcfind are installed, beside every other companion. | `ssc install projectbuilder` |
| **combineall** | Writes `char[source]` **itself**: its harmonization layer stamps each mapped variable with `"oldname (file, year)"` while stacking yearly releases, so a combineall-built panel is srcfind-searchable with no srctag call at all. srctag then adds what the stamp lacks (an agency, a URL) without disturbing it. | `ssc install combineall` |
| **datadictionary** | Harvests `char[source]` into a dedicated **srctag column** of its codebook workbook (with every other characteristic beside it), so someone without Stata can look up each variable's provenance in the finished codebook. Its `dofile()` option snapshots *all* metadata, lineage tags included, into a relabel do-file. | `ssc install datadictionary` |
| **srcfind** | Included in this package: the reader for everything srctag writes. | (included) |

The round trip that makes the tags durable: send data out as a bare CSV,
get it back edited, restore every tag in one `do`:

```stata
datadictionary, dofile("relabel.do")
export delimited using "share.csv", nolabel quote replace
* ... collaborator edits share.csv in R / Python / Excel ...
import delimited using "share.csv", varnames(1) case(preserve) bindquote(strict) clear
do relabel.do        // labels AND srctags restored
srctag sign          // re-fingerprint the returned data
```

The last step is `sign`, not `verify`: `sign` stores the signature in
dataset-level characteristics, which a CSV cannot store, so the returned
file has no signature to check.

For corrections to the tags themselves, export with `srcfind , all
saving("lineage.dta")`, let the reviewer edit that file, and fold the
edits back with `srctag apply using "lineage.dta", replace`. The overwrite
guard still applies, and a receipt reports every row. (The datadictionary
workbook is for reading; route metadata corrections through this file
instead.)

## Testing

The package includes a test battery as an ancillary file. Get it with `ssc install srctag, all`, or from GitHub with:

```stata
net get srctag, from("https://raw.githubusercontent.com/ericabooth/srctag-stata-public/main/")
```

Then run it:

```bash
stata-mp -b do test_srctag.do
```

22 numbered blocks cover the tagging contract, guard semantics, the manifest,
save/use persistence, every search mode, the warehouse scan, audits,
exports, sign/verify, `$` inside tag text, and the 80-column apply receipt.

## Changes

- **2.0.4 (2026-12-10):** wording only. Error messages, help files, and
  comments use plainer verbs (the overwrite error now says a variable
  "already has" the tag), the help files and package description give the
  authors' affiliations, and the README drops its dashes. No change in
  behavior.
- **2.0.3 (2026-11-26):** the `srctag apply` receipt fits in 80 columns; its
  two longest lines (the src_vintage skip line and the signed-data hint) now
  continue on a second line, and a long list of skipped variables wraps.
  `srcfind, saving(file, replace)` no longer prints a stray
  "(file ... not found)" note when the file does not exist yet. srcfind
  moves from 2.0.1 to 2.0.3 so both commands share the package version.
- **2.0.2 (2026-11-20):** `vintage()` writes `src_vintage` as well as
  `source_vintage`, as do `key(source_vintage)` and `srctag apply`. 2.0.0 and
  2.0.1 wrote only `source_vintage`, so codebooks that read the structured
  schema's `src_vintage` showed a blank vintage. The `replace` guard still
  applies to `source_vintage` only, and `src_vintage` follows it. In
  `srctag apply`, a variable's `source_vintage` row sets both names; its
  `src_vintage` row is discarded, and the receipt reports it in one of two ways: a
  silent skip when the row's value matches `source_vintage`, or a warning
  naming the row when the two disagree, with the count returned in
  `r(n_mirror)` and `r(n_mirror_diff)`. `key(src_vintage)` sets only
  `src_vintage`; use `vintage()` or `key(source_vintage)` to set both schemas.
- **2.0.1 (2026-11-09):** a `$` inside tag text (OData/Socrata
  `?$where=` URLs, `$USD`) is kept everywhere. In 2.0.0, `srctag show`,
  `srcfind` report lines and `saving()` rows, and the `_dta[sources]` manifest
  macro-expanded it away, so a `saving()`/`srctag apply, replace` round trip
  overwrote good tags with mangled ones. The README round-trip recipe now ends
  with `srctag sign`, matching the help.
- **2.0.0 (2026-08-08):** structured-field schema, `show`, warehouse scan, and
  `apply`.

## Companion book

`srctag` is used in Chapter 6 of:

Booth, E. A., and E. Teas. January 2027. *Applied Program Evaluation Using Stata:
A Practical Workflow from Data to Deliverables*. Austin, TX: Applied Evidence Press.
<https://ericabooth.github.io/applied-evaluation-stata/>

## Authors

Eric A. Booth, Sr Researcher, Texas 2036 (eric.a.booth@gmail.com)

Elizabeth Teas, Sr Research Scientist, Far Harbor, LLC (easohns@gmail.com)

Support: eric.a.booth@gmail.com

## License

MIT. See [LICENSE](LICENSE).
