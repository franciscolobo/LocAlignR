# Phase 5C: offline HTML reports

Export results > HTML report opens a dialog for scope and sections. The legacy HTML report remains available. The selected query is the query associated with the selected hit (not an independent overview dropdown). Filtered scope requires synchronized DT row indices; an empty filter does not fall back to all rows. Complete scope contains all HSPs, not rows for no-hit queries. Source XML iteration count is included in reproducibility.

The standalone file uses HTML/CSS, embedded SVG, native details sections and inline JavaScript for table search/sort. No CDN, Pandoc, Shiny server or new R dependency. Graphics are static with tooltips, not linked to the running inspector. Taxonomy is a scoped count table by phylum (or scientific name), not a recreation of the Taxonomy tab. XML metadata may include local database paths; review before sharing.

Limits: overview first 20 scoped queries, existing per-query hit/HSP limits; architecture first 40 scoped hits; pairwise first 100 scoped HSPs and at most 100,000 alignment columns (selected HSP prioritized). Counts and limits are explicit. All scoped rows are included when the results table section is enabled. Architecture includes only scoped HSPs. No persistent settings or package version change.

Run `testthat::test_local('.', filter='alignment_html_report', reporter='check')` and full suite. Test report scopes, offline browser search/sort, embedded graphics and large reports manually. R runtime validation pending.
