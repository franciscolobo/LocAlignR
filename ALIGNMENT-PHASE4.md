# Phase 4 — simplified navigation

- Overview: Focus on selected HSP shows its inclusive query span plus 10% flanking context (at least one native position per side, bounded by sequence length). The selected HSP must be present in the displayed overview. Show full sequence restores the complete coordinate range. Ranking, filtering, coverage denominator and HSP coordinates remain unchanged.
- Architecture: one focus action sets both native-coordinate windows together. Full ribbons retain the prior shared scale where units match; focused ribbons use independent scales and explicitly say so. SVG clipping retains endpoint correspondence; this is not residue-level mapping. Dot plot remains endpoint based.
- Manual zoom, pan and coordinate-range inputs are removed. Focus is temporary, reset when the selected HSP/query/document changes or the selected HSP is excluded from the overview. No new dependencies or preference file changes.
- Pairwise: Go to alignment position accepts native query or subject coordinate and scrolls to the containing block in the chosen HSP; translated codons and reversed endpoints use the existing alignment column model. No implicit change of HSP.
- Table: selection navigation attempts to switch to the page containing the chosen XML row using DT's filtered and sorted rows_all and current page length. It never clears filters. When DT has not reported its state, pagination is left unchanged.

Run the full test suite in a fresh R session. Manually test focus and full sequence in both views, including multiple queries, filters, reverse and translated alignments, full-length HSPs and loading a new XML. R/Shiny execution was not available during packaging.
