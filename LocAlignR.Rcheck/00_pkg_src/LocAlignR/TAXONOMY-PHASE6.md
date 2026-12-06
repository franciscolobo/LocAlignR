# Phase 6: taxonomic result exploration

Apply on feature/taxonomy after Phase 5 and the tooltip escaping fix. This patch adds a Taxonomy tab. It does not alter the native search, metadata matching, existing result table, XML, HTML report, registry, or installer.

## Apply

```sh
git apply --check /tmp/localignr-taxonomy-phase6/LocAlignR-taxonomy-phase6.patch
git apply /tmp/localignr-taxonomy-phase6/LocAlignR-taxonomy-phase6.patch
git diff --check
```

## Test

```sh
conda activate localignr
Rscript scripts/test_taxonomy_summary.R
Rscript scripts/test_taxonomy_backend.R
Rscript -e 'shiny::runApp("inst/app", launch.browser = TRUE)'
```

Optional: `Rscript -e 'pkgload::load_all(); testthat::test_dir("tests/testthat", filter="^taxonomy-summary$")'`.

- Open a taxonomy-aware result and select the Taxonomy tab. Verify rank counts, percentage totals, query selection, and the summary TSV.
- For multiple HSPs to one subject, HSP count exceeds unique subject count. Distinct TaxIDs count identified nodes, not species unless all assignments are to species.
- Select a query, then a rank group. Click an HSP and verify its displayed alignment against the main result table (xml_row is the original row number).
- Inspect hierarchy root and choose a lower node. Child counts are for returned hits within each branch; direct assignments and unresolved taxonomy are shown as special categories. The diagram shows at most 12 categories; the table shows all.
- Verify that multiple queries with identical descriptions remain separate by XML iteration and that selecting All queries counts a subject only once (by exact returned hit ID).
- For unresolved hits, HSP and subject summaries retain unassigned groups; distinct identified TaxIDs exclude unresolved hits. A resolved TaxID without the chosen rank is counted in the unassigned rank group.
- Verify no-hit and conventional/remote results display a message rather than error; the original results tab must still work.
- Check imported XML associated with a valid taxonomy database.

## Interpretation and limitations

Counts reflect returned alignments only, not the background database or organism abundance. Group identities are TaxIDs, not potentially ambiguous scientific names. Queries without HSPs are omitted from the query selector. The rank plot is limited to the selected top groups, but the table and summary export include all groups. Hierarchy is an NCBI classification tree, not an evolutionary-distance tree. The subset selector filters the current query and rank group without altering the original results or reports. The subset TSV includes all HSPs matching these selectors, not additional DataTables search filters. No new dependencies. The full taxonomy index is still loaded by Phase 5, and its memory/performance optimization remains separate.

## Commit

```sh
git add inst/app/R/17_taxonomy_summary.R inst/app/server.R inst/app/ui/main_tabs.R tests/testthat/helper-source-app.R tests/testthat/test-taxonomy-summary.R scripts/test_taxonomy_summary.R TAXONOMY-PHASE6.md
git commit -m "Add taxonomic composition summaries and hierarchical hit exploration"
git push
```

Patch compatibility and whitespace checks were performed against the release-review archive with Phases 1–5 applied, including the tooltip fix. R execution and actual Shiny rendering were unavailable in the authoring environment; run the tests above locally.
