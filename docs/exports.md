# Results and exports

[User guide](user-guide.md) · [Visualization](alignment-visualization.md)

## Complete results

In Alignment results, **Export results** offers CSV, TSV, Excel, XML, HTML report and Legacy HTML report. CSV/TSV/Excel contain returned HSP rows across all queries, independent of table filters; queries without hits do not generate HSP rows. CSV/TSV preserve raw score strings and include native endpoints, lengths, frames and associated metadata where available. Excel includes alignment text. XML preserves alignment engine records; compatible concatenated XML can be normalized when loaded. Retain the original input XML separately if byte-for-byte provenance matters.

The search panel offers Search strategy (JSON) and Job report (YAML). Save these with the XML, database version and engine version. Strategy files describe settings, not a portable copy of the database. Taxonomy exports are available in the Taxonomy tab.

## Selected HSP

In Pairwise alignment > Export, choose HTML, Plain text, Aligned FASTA or Ungapped HSP FASTA. FASTA contains the two selected HSP sequences only, not full-length query or subject sequences. Aligned FASTA retains alignment gaps; ungapped removes gap characters. Translated searches export amino acids and retain native coordinate units and frames in headers. Masked X characters are not restored.

## Graphics

In HSP overview or Alignment architecture, choose Export. SVG is the vector format and requires no optional conversion packages. PDF requires `rsvg`; PNG requires `rsvg` and `png`. Both conversion packages are included in the official 0.4.0 Conda distributions; source-only installations may need to install them separately. PNG width can be 1–20 inches with 150, 300 or 600 DPI; height follows the graphic aspect ratio. Conversion rejects outputs above 40 million pixels or 30,000 pixels on either side. Reduce width or DPI, or use SVG. Graphics include the full rendered figure, a white background and legends. Hover-only tooltips are not printed in PDF or PNG. Exports reflect current query, ranking, scope and HSP display mode.

## Configurable offline HTML report

Choose Export results > HTML report. Select a scope:

| Scope | Included HSPs |
| --- | --- |
| Selected HSP | Current HSP |
| Selected hit | All HSPs in current hit |
| Query of selected hit | All returned HSPs of the query associated with the selected hit |
| Filtered results | Rows passing the synchronized table filters, across pages |
| Complete search | All returned HSPs |

The default scope is Query of selected hit. The separate overview query selector does not determine this scope. Filtered scope requires synchronized table rows; an empty filter does not revert to all results.

Choose sections: Search information, Results table, HSP overview, Alignment architecture and dot plot, Pairwise alignments, Taxonomic composition, and Reproducibility. The report is self-contained with embedded CSS, JavaScript and SVG. The included table can be searched and sorted; sections can be collapsed. The report includes all scoped HSPs in its table if selected, while figures and detailed pairwise alignments are bounded for readability and file size: up to 20 overview queries, 40 architecture hits, 100 pairwise HSPs and 100,000 alignment columns. Overview hit limits also apply. Omission counts are shown. Architecture figures retain all scoped valid HSPs rather than applying temporary selection emphasis.

Review the exported HTML before sharing: it can contain biological sequences, local paths, database metadata and search settings. Use a narrower scope for large reports. Legacy HTML remains available for compatibility.
