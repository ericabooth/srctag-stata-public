* test_srctag.do -- behavioral contract for srctag + srcfind v2.0.5
* Run from the directory that contains srctag.ado and srcfind.ado:
*   do test_srctag.do
clear all
adopath ++ "`c(pwd)'"
set varabbrev off

sysuse auto, clear

* --- (1) stamp and read back (v1 front door, unchanged) ----------------------
srctag price mpg, source(dealer file 2026) vintage(2026-07)
assert r(n) == 2
local s : char price[source]
assert `"`s'"' == "dealer file 2026"
local v : char mpg[source_vintage]
assert `"`v'"' == "2026-07"

* --- (2) refuse silent overwrite; allow with replace -------------------------
capture noisily srctag price, source(other)
assert _rc == 110
srctag price, source(EPA extract) replace
local s : char price[source]
assert `"`s'"' == "EPA extract"

* --- (2b) re-stamping the IDENTICAL value is a no-op, not an error -----------
* (a tagging do-file must be rerunnable top to bottom)
capture noisily srctag price, source(EPA extract)
assert _rc == 0
local s : char price[source]
assert `"`s'"' == "EPA extract"

* --- (3) srcfind by pattern and all (v1 contract) ----------------------------
srctag weight length, source(dealer file 2026)
srcfind dealer, noreport
assert r(n) == 3
assert strpos("`r(varlist)'", "mpg") > 0
srcfind , all noreport
assert r(n) == 4
srcfind nomatch, noreport
assert r(n) == 0

* --- (3b) dataset-level manifest accumulates unique sources ------------------
local m : char _dta[sources]
assert strpos(`"`m'"', "dealer file 2026") > 0
assert strpos(`"`m'"', "EPA extract") > 0

* --- (3c) manifest membership is entry-exact, not substring ------------------
* "dealer" is a substring of "dealer file 2026" and still gets its own entry
srctag turn, source(dealer)
local m : char _dta[sources]
assert strpos(`"`m'"', "; dealer") > 0 | substr(`"`m'"', 1, 6) == "dealer"
* ... and stamping the same source twice does not duplicate the entry
srctag trunk, source(dealer)
local m2 : char _dta[sources]
assert `"`m2'"' == `"`m'"'

* --- (4) characteristics persist through save/use -----------------------------
tempfile t
save "`t'"
use "`t'", clear
local s : char mpg[source]
assert `"`s'"' == "dealer file 2026"

* --- (5) structured fields write the src_* schema ----------------------------
srctag headroom, agency(TWC) dataset(wage ledger) url(https://example.gov/twc) ///
    vintage(2025q3) category(labor)
local a : char headroom[src_agency]
assert `"`a'"' == "TWC"
local d : char headroom[src_dataset]
assert `"`d'"' == "wage ledger"
local u : char headroom[src_url]
assert `"`u'"' == "https://example.gov/twc"
* vintage() writes the v1 slot even when given with structured fields
local vv : char headroom[source_vintage]
assert `"`vv'"' == "2025q3"

* --- (5b) key()/value() writes an arbitrary characteristic -------------------
srctag headroom, key(src_confidence) value(high)
local k : char headroom[src_confidence]
assert `"`k'"' == "high"
capture noisily srctag headroom, key(src_confidence)
assert _rc == 198
capture noisily srctag headroom, value(low)
assert _rc == 198

* --- (5c) the guard covers structured fields too -----------------------------
capture noisily srctag headroom, agency(BLS)
assert _rc == 110
srctag headroom, agency(BLS) replace
local a : char headroom[src_agency]
assert `"`a'"' == "BLS"

* --- (6) srctag show runs and errors correctly -------------------------------
srctag show headroom
capture noisily srctag show nosuchvar
assert _rc == 111
capture noisily srctag show
assert _rc == 198

* --- (7) srcfind reaches structured fields by default ------------------------
srcfind ledger, noreport
assert r(n) == 1
assert "`r(varlist)'" == "headroom"

* --- (8) match modes: exact, wildcard, case sensitivity ----------------------
srcfind dealer, exact noreport
* exact "dealer" matches turn and trunk, not "dealer file 2026"
assert r(n) == 2
assert wordcount("`r(varlist)'") == 2
srcfind "dealer*", wildcard noreport
assert r(n) == 5
srcfind DEALER, noreport
assert r(n) == 5
srcfind DEALER, casesensitive noreport
assert r(n) == 0
capture noisily srcfind x, exact wildcard
assert _rc == 198

* --- (9) char() restricts the search to one characteristic -------------------
srcfind BLS, char(src_agency) noreport
assert r(n) == 1
srcfind dealer, char(src_agency) noreport
assert r(n) == 0

* --- (10) into() hands the varlist to the calling scope ----------------------
srcfind dealer, noreport into(myhits)
assert wordcount("`myhits'") == 5

* --- (11) tags and values subcommands ----------------------------------------
srcfind tags, nolinks
assert r(N_tags) >= 4
assert strpos("`r(tags)'", "source") > 0
srcfind values source, nolinks
assert r(N_values) >= 3
srcfind values src_agency, nolinks
assert r(N_values) == 1

* --- (12) warehouse scan: dir() reads headers, not data ----------------------
* build a little warehouse in a scratch folder
local wh "`c(tmpdir)'/srcfind_wh_test"
capture mkdir "`wh'"
preserve
    sysuse auto, clear
    srctag price mpg, source(TWC wage file) vintage(2026q2) replace
    quietly save "`wh'/tagged.dta", replace
    sysuse bplong, clear
    quietly save "`wh'/untagged.dta", replace
    clear
    set obs 0
    generate byte empty_var = .
    srctag empty_var, source(TWC empty) replace
    quietly save "`wh'/zero_obs.dta", replace
restore
* memory must be untouched by the scan (frames do the work)
local before = _N
srcfind TWC, dir("`wh'") noreport
assert r(n) == 3
assert r(nfiles) == 3
assert strpos(`"`r(files)'"', "tagged.dta") > 0
assert strpos(`"`r(files)'"', "zero_obs.dta") > 0
assert strpos(`"`r(files)'"', "untagged") == 0
assert _N == `before'
local s : char price[source]
assert `"`s'"' == "EPA extract"
* a directory that is not there errors clearly
capture noisily srcfind TWC, dir("`wh'/nope") noreport
assert _rc == 601
* clean the scratch warehouse
capture erase "`wh'/tagged.dta"
capture erase "`wh'/untagged.dta"
capture erase "`wh'/zero_obs.dta"
capture rmdir "`wh'"

* --- (13) profile chains srcfind into srctag show ----------------------------
srcfind BLS, char(src_agency) profile

* --- (15) untagged audit and not inversion -----------------------------------
srcfind , untagged noreport
* auto has 12 vars; tagged so far: price mpg weight length turn trunk headroom
assert r(n) == 5
srcfind dealer, not noreport
* complement of the 5 dealer matches over all 12 vars
assert r(n) == 7
capture noisily srcfind , not noreport
assert _rc == 198
capture noisily srcfind dealer, untagged noreport
assert _rc == 198
capture noisily srcfind dealer, not all noreport
assert _rc == 198

* --- (16) local() hands off like into() --------------------------------------
srcfind dealer, noreport local(lhits)
assert "`lhits'" == "`myhits'"

* --- (17) saving() writes the metadataset ------------------------------------
tempfile meta
srcfind , all noreport saving("`meta'", replace)
preserve
    use "`meta'", clear
    assert _N >= 8
    confirm variable file varname charname value
    quietly count if varname == "headroom" & charname == "src_agency"
    assert r(N) == 1
restore

* --- (18) sign and verify catch stale provenance -----------------------------
srctag sign
local sg : char _dta[src_signature]
assert `"`sg'"' != ""
srctag verify
assert r(match) == 1
quietly replace price = price + 1 in 1
capture noisily srctag verify
assert _rc == 459
quietly replace price = price - 1 in 1
srctag verify
assert r(match) == 1
preserve
    clear
    set obs 1
    generate x = 1
    capture noisily srctag verify
    assert _rc == 198
restore

* --- (19) apply: the human-review round trip ---------------------------------
* export the tags, edit them the way a metadata reviewer would, fold the
* edits back in with the guard and receipt intact
tempfile lin lin2
srcfind , all noreport saving("`lin'.dta", replace)
preserve
    use "`lin'.dta", clear
    * reviewer corrects one vintage, clears one notes-style tag via a new
    * row, retags a variable that no longer exists, and leaves the rest
    quietly replace value = "2026-08" if varname == "mpg" & charname == "source_vintage"
    quietly count
    local addrow = r(N) + 1
    quietly set obs `addrow'
    quietly replace varname  = "ghostvar"    in `addrow'
    quietly replace charname = "source"      in `addrow'
    quietly replace value    = "phantom file" in `addrow'
    quietly save "`lin2'.dta", replace
restore
* without replace: the changed vintage is held back, nothing else changes
srctag apply using "`lin2'.dta"
assert r(n_held) == 1
assert r(n_applied) == 0
assert r(n_skipped) == 1
local vv : char mpg[source_vintage]
assert `"`vv'"' == "2026-07"
* with replace: the edit is applied; unchanged rows report as already current
srctag apply using "`lin2'.dta", replace
assert r(n_applied) == 1
assert r(n_held) == 0
local vv : char mpg[source_vintage]
assert `"`vv'"' == "2026-08"
* rerun is a no-op (everything already current)
srctag apply using "`lin2'.dta", replace
assert r(n_applied) == 0
assert r(n_same) >= 1
* a new source value applied through apply reaches the manifest
preserve
    clear
    quietly set obs 1
    generate str32 varname  = "turn"
    generate str32 charname = "source"
    generate str244 value   = "auditor list 2026"
    quietly save "`lin2'.dta", replace
restore
srctag apply using "`lin2'.dta", replace
assert r(n_applied) == 1
local m : char _dta[sources]
assert strpos(`"`m'"', "auditor list 2026") > 0
* a file without the expected layout errors clearly
preserve
    sysuse bplong, clear
    quietly save "`lin2'.dta", replace
restore
capture noisily srctag apply using "`lin2'.dta"
assert _rc == 198
capture noisily srctag apply using "`c(tmpdir)'/no_such_file_xyz.dta"
assert _rc == 601

* --- (14) the book's printed example, verbatim -------------------------------
preserve
    clear
    set obs 5
    generate q_wage  = 100
    generate q_hours = 40
    srctag q_wage q_hours, source(TWC wage file) vintage(2026q2)
    assert r(n) == 2
    srcfind TWC
    assert r(n) == 2
    assert "`r(varlist)'" == "q_wage q_hours"
restore

* --- (20) a $ inside tag text is kept by show, srcfind, saving(), apply (2.0.1)
preserve
    sysuse auto, clear
    char price[src_url] "https://data.texas.gov/resource/abcd-1234.json?\$where=year>2020&\$limit=5000"
    char price[source] "\$USD dealer list"
    local want : char price[src_url]
    assert strpos(`"`macval(want)'"', char(36) + "where") > 0
    srctag show price
    srcfind USD
    assert "`r(varlist)'" == "price"
    tempfile lin19
    srcfind, all noreport saving("`lin19'.dta", replace)
    srctag apply using "`lin19'.dta", replace
    local got : char price[src_url]
    assert `"`macval(got)'"' == `"`macval(want)'"'
    local got : char price[source]
    assert `"`macval(got)'"' == char(36) + "USD dealer list"
    use "`lin19'.dta", clear
    quietly count if strpos(value, char(36) + "limit=5000") > 0
    assert r(N) == 1
    sysuse auto, clear
    srctag price, source("\$USD list") url("https://x.org/a?\$top=5")
    local got : char price[src_url]
    assert `"`macval(got)'"' == "https://x.org/a?" + char(36) + "top=5"
    local m : char _dta[sources]
    assert `"`macval(m)'"' == char(36) + "USD list"
restore

* --- (21) src_vintage follows source_vintage (2.0.2) ---------------------------
* codebooks built on the structured schema read src_vintage; 2.0.0 and 2.0.1
* wrote vintage() only to source_vintage
sysuse auto, clear
* vintage() writes both names
srctag price mpg, agency("EPA") vintage("2024")
foreach v in price mpg {
    local a : char `v'[source_vintage]
    local b : char `v'[src_vintage]
    assert "`a'" == "2024" & "`b'" == "2024"
}
* the guard covers source_vintage: a refused change writes neither name
capture noisily srctag price, vintage("2025")
assert _rc == 110
local b : char price[src_vintage]
assert "`b'" == "2024"
srctag price, vintage("2025") replace
local b : char price[src_vintage]
assert "`b'" == "2025"
* a src_vintage set by a direct char is brought into line, not refused
char length[src_vintage] "direct char value"
srctag length, vintage("2024")
local b : char length[src_vintage]
assert "`b'" == "2024"
* a stale src_vintage beside a matching source_vintage is resynced
char mpg[src_vintage] "stale"
srctag mpg, vintage("2024")
local b : char mpg[src_vintage]
assert "`b'" == "2024"
* key(source_vintage) writes both
srctag turn, key(source_vintage) value(K1)
local b : char turn[src_vintage]
assert "`b'" == "K1"
* a $ in the vintage is kept in src_vintage
srctag weight, vintage("\$where=year>2020")
local b : char weight[src_vintage]
assert `"`macval(b)'"' == char(36) + "where=year>2020"
srctag show weight
* apply: a corrected source_vintage row sets both names whatever the row
* order; a src_vintage row that disagrees with its source_vintage row is
* discarded and reported in r(n_mirror_diff)
tempfile lin21 e21 s21
srcfind , all noreport saving("`lin21'.dta", replace)
preserve
    use "`lin21'.dta", clear
    quietly replace value = "NEW"  if varname == "price" & charname == "source_vintage"
    quietly replace value = "ONLY" if varname == "mpg"   & charname == "src_vintage"
    quietly save "`e21'.dta", replace
    gsort charname varname
    quietly save "`s21'.dta", replace
restore
foreach f in e21 s21 {
    preserve
        srctag apply using "``f''.dta", replace
        assert r(n_applied) == 1
        assert r(n_mirror_diff) == 2
        local a : char price[source_vintage]
        local b : char price[src_vintage]
        assert "`a'" == "NEW" & "`b'" == "NEW"
        local b : char mpg[src_vintage]
        assert "`b'" == "2024"
    restore
}
* apply: an unedited export (every src_vintage row matches its
* source_vintage row) counts as n_mirror, never n_mirror_diff
tempfile lin21b
preserve
    srcfind , all noreport saving("`lin21b'.dta", replace)
    srctag apply using "`lin21b'.dta", replace
    assert r(n_applied) == 0
    assert r(n_mirror_diff) == 0
    assert r(n_mirror) >= 1
restore

* key(src_vintage) is a direct write to src_vintage only; it does not
* backfill source_vintage.  Use vintage() or key(source_vintage) to set both.
sysuse auto, clear
srctag price, key(src_vintage) value(K2)
local a : char price[source_vintage]
local b : char price[src_vintage]
assert "`a'" == "" & "`b'" == "K2"

* --- (22) receipts fit 80 columns; saving() prints no stray note (2.0.3) ----
* Each log runs at linesize 255 so Stata wraps nothing itself: a receipt
* line over 80 columns is one srctag printed.  Every receipt branch fires:
* applied, held, skipped variables (a list that must wrap), mirror rows,
* discarded mirror rows, and the signed-data hint.
sysuse auto, clear
srctag price mpg, agency(TWC) dataset(annual wage extract) vintage(2019-2021)
srctag weight, source(assigned at intake) notes(stable across years)
srctag sign
tempfile lin22b note22 rcpt22
* a plain name with no extension (a tempfile name can include one)
local lin22 `"`c(tmpdir)'/srctag_test22_`=runiformint(1, 1e6)'"'
capture erase `"`lin22'.dta"'
local ls0 = c(linesize)
set linesize 255
quietly log using `"`note22'"', text replace name(note22)
* saving() to a file that does not exist yet, with and without .dta
srcfind , all noreport saving("`lin22'.dta", replace)
capture erase `"`lin22'.dta"'
srcfind , all noreport saving("`lin22'", replace)
confirm file `"`lin22'.dta"'
* ... and over an existing file, which replace must still overwrite
srcfind , all noreport saving("`lin22'", replace)
quietly log close note22
preserve
    use `"`lin22'.dta"', clear
    quietly replace value = "2019q1-2021q4" if varname == "price" & ///
        inlist(charname, "source_vintage", "src_vintage")
    quietly replace value = "MISMATCH" if varname == "mpg" & ///
        charname == "src_vintage"
    quietly replace value = "edited notes" if varname == "weight" & ///
        charname == "source_notes"
    quietly count
    local n0 = r(N)
    quietly set obs `= `n0' + 6'
    forvalues k = 1/6 {
        quietly replace varname  = "gone_var_number_`k'" in `= `n0' + `k''
        quietly replace charname = "source" in `= `n0' + `k''
        quietly replace value    = "phantom" in `= `n0' + `k''
    }
    quietly save "`lin22b'.dta", replace
restore
quietly log using `"`rcpt22'"', text replace name(rcpt22)
srctag apply using "`lin22b'.dta"
assert r(n_held) == 2 & r(n_mirror_diff) == 1 & r(n_skipped) == 6
quietly log close rcpt22
quietly log using `"`rcpt22'"', text append name(rcpt22)
srctag apply using "`lin22b'.dta", replace
assert r(n_applied) == 2 & r(n_mirror) == 1
quietly log close rcpt22
set linesize `ls0'
capture erase `"`lin22'.dta"'
tempname fh
* the srcfind log: no "(file ... not found)" note
local stray 0
file open `fh' using `"`note22'"', read text
file read `fh' line
while r(eof) == 0 {
    if strpos(`"`macval(line)'"', "not found") local stray 1
    file read `fh' line
}
file close `fh'
assert `stray' == 0
* the apply log: receipt lines (not the echoed commands) fit 80 columns,
* and the wrapped skipped list still names all six variables both times
local maxlen 0
local ngone 0
file open `fh' using `"`rcpt22'"', read text
file read `fh' line
while r(eof) == 0 {
    if substr(`"`macval(line)'"', 1, 2) != ". " {
        local maxlen = max(`maxlen', strlen(`"`macval(line)'"'))
        local ngone = `ngone' + (strlen(`"`macval(line)'"') - ///
            strlen(subinstr(`"`macval(line)'"', "gone_var_number_", "", .))) / 16
    }
    file read `fh' line
}
file close `fh'
di as txt "longest receipt line: `maxlen'"
assert `maxlen' <= 80 & `maxlen' > 60
assert `ngone' == 12

* --- (23) every search link in show and values finds the variable (2.0.5) ------
* the links are read from a SMCL log and run as commands
sysuse auto, clear
char weight[source] "\$USD, wage file"
char weight[source_vintage] "2024, second release"
char weight[src_vintage] "2024, second release"
char weight[source_notes] "self-reported; overstated, for pre-1975 models"
char weight[src_agency] "Dept. of Labor, BLS"
char weight[src_dataset] "\$USD wages in 2019"
char weight[src_category] "plain text"
tempfile sm23
set linesize 255
quietly log using `"`sm23'"', smcl replace name(sm23)
srctag show weight
srcfind values source
srcfind values source_notes
quietly log close sm23
set linesize `ls0'
* a link that lost the escape of $ would search for the global
global USD "no such text"
local nlink 0
file open `fh' using `"`sm23'"', read text
file read `fh' line
while r(eof) == 0 {
    mata: st_local("lk", regexm(st_local("line"), "\{stata " + char(96) + char(34) + "(srcfind .*)" + char(34) + char(39) + ":") ? regexs(1) : "")
    if `"`macval(lk)'"' != "" {
        `lk'
        assert "`r(varlist)'" == "weight"
        local ++nlink
    }
    file read `fh' line
}
file close `fh'
assert `nlink' == 8
global USD

di as res "ALL TESTS PASSED"
