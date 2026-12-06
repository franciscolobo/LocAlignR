# Phase 2B — Results workspace redesign

Baseline: Phase 2 plus the namespace-validation and overview-scope fixes. No changes to the XML parser, biological coordinate mapping, taxonomy calculations, pairwise renderer, or exports.

## Layout

- Results table above inspector in a resizable vertical split; each pane scrolls independently. Drag the divider, or focus it and use Up/Down/Home/End. Expand workspace temporarily hides the task sidebar; Restore sidebar reverses this. Maximize inspector hides the table until Restore split.
- Results table: one row per HSP (not one row per hit). Explicit View button, query number, accession/description, identity and query-span bars, numeric sorting/filtering, compact page size, and DT's bundled Columns control. Query span is the inclusive HSP query-coordinate span divided by query length, not the union of HSPs or subject-residue coverage. Full query ID, coordinate columns, and other metadata remain available via Columns. Original export schemas are unchanged.
- Inspector: Pairwise alignment and HSP overview tabs; compact statistics, expandable detailed metadata, display controls, plain text, and existing HTML download. Taxonomy exploration remains exclusively in the existing top-level Taxonomy tab; no inspector shortcut or duplicate tab. Architecture is deferred to Phase 3.
- On a new XML document the best-scoring HSP is initially selected (ties broken by lowest E-value, then XML order). Clicking table rows/View buttons or overview segments selects the document-local HSP. The HSP dropdown selects a sibling HSP. Previous/Next hit navigates distinct XML hits in best-HSP score order across returned results, not current DT filters or page order. At ends it stays on the end hit. Overview retains its explicit all/filtered scope. A selection outside the currently visible table page/filter remains inspectable; the table is not automatically repaginated or filters cleared.
- HSP segment interactions support mouse and Enter/Space. No additional R packages; uses existing DT Buttons extension, local CSS and JavaScript. No network dependency introduced.

## Verification

From a fresh R prompt run `testthat::test_local(".")`. New tests cover ordering, duplicated IDs, hit-level navigation, identity/span, interactive SVG identifiers, table configuration, and compact metrics. The authoring environment has no R runtime, so these tests and browser interactions have not been executed there. JavaScript syntax and patch whitespace are checked.

Manual acceptance: load existing XML (including multiple queries/hits/HSPs); verify first hit is automatically visible, View and row clicks work, HSP dropdown updates inspector, previous/next steps by hit, clicking overview selects correct HSP, switching tabs preserves selection, resize/expand/restore work, and original filtered scope, taxonomy and exports remain operational. Test empty results and a second XML load to ensure old selection is reset. Validate long labels and horizontal scrolling at different window widths.
