# Phase 5: offline taxonomy annotation

Apply after validated Phases 1–4 using `git apply --check` then `git apply`.
No new dependencies, downloads or installer changes. Source the development app with
`Rscript -e 'shiny::runApp("inst/app", launch.browser = TRUE)'`.

## Behavior

- The registered snapshot supplies scientific names, parent links, ranks and merged IDs.
- Canonical sequence_taxid.tsv takes precedence over header metadata. Unknown/deleted IDs remain NA.
- One in-memory taxonomy index is cached per session; first lookup may be slow and use substantial RAM.
- Taxonomic columns are selectable; all lineage fields appear in existing tooltips and metadata exports.
- Scientific-name lookup is explicit (Find taxa), capped at 50 results; copy TaxIDs into the existing filter.
- Imported XML is unannotated unless the user explicitly opts into using the selected local database before uploading.
  The selected database must correspond to the XML source. This cannot be proven from arbitrary XML.
- Native searches capture the selected database context, not the live selector. No attempt is made to detect
  replacement of database files on disk under the same path.
- Exact subject identifiers take precedence over unambiguous accession/legacy aliases. Ambiguous aliases are not joined.
- Taxonomy failures display a warning and preserve existing metadata/results.
- The curated database remains unchanged until installer provisioning supplies its canonical mapping and snapshot.

## Validation

Run the Phase 4 integration test again: `Rscript scripts/test_taxonomy_backend.R`.
With testthat/pkgload available:

```sh
Rscript -e 'pkgload::load_all(); testthat::test_dir("tests/testthat", filter="^taxonomy-annotation$")'
```

In Shiny, use a Phase 3 taxonomy-aware database with known human/mouse sequences.
Run BLAST and DIAMOND, select class/genus/species in results, verify tooltips and selected HSPs,
export HTML and XLSX, test no-hit searches and ordinary databases. Look up Mammalia and 40674,
then use the returned ID in the filter. Import XML both with and without explicit database association.
Test switching the selected database after import; annotations must remain associated with the captured context.
Check memory and startup/first lookup time with the real snapshot.

R and native engines were not available in the patch authoring environment. Runtime validation is pending.
