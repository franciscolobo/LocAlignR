# User guide — 0.4.0 development

[Documentation index](../README.md#documentation) · [Stable installation](installation.md)

## Start a search

Launch LocAlignR and inspect **Diagnostics** for engine paths and versions. Open the search panel, select **Paste** or **Upload FASTA**, and provide sequences of the appropriate molecule type. Choose the aligner, program and compatible database:

| Engine | Program | Input | Database |
| --- | --- | --- | --- |
| BLAST | blastp | Protein | Protein |
| BLAST | blastn | Nucleotide | Nucleotide |
| BLAST | blastx | Nucleotide | Protein |
| BLAST | tblastn | Protein | Nucleotide |
| BLAST | tblastx | Nucleotide | Nucleotide |
| DIAMOND | blastp | Protein | Protein |
| DIAMOND | blastx | Nucleotide | Protein |

Set the e-value (default 1e-5); inspect presets and **Show advanced parameters** before running. Parameter availability depends on program and engine. For taxonomy-aware local databases, optionally select **Include taxa** or **Exclude taxa**, choose taxa and review the preview. See [database management](database-management.md).

Local searches do not send query sequences to NCBI. The special remote BLAST selections `nr` and `nt` do transmit queries. Avoid remote searches for confidential sequences. During expensive operations, progress notifications identify the current stage; they are not an estimate of remaining time or a cancellation control.

## Load a previous analysis

Open **Load saved alignment XML** and select the XML file. Use BLAST-compatible XML (BLAST outfmt 5 or compatible DIAMOND XML), not tabular output or XML2. Compatible concatenated BLAST documents are normalized internally; original query descriptions and separate query iterations are retained. If you know the exact local database used, select it and enable **Use currently selected local database for metadata and taxonomy (must match XML source)**. Otherwise leave this unchecked. Incorrect database association can produce incorrect annotations.

## Explore results

Open **Alignment results**. Each table row represents one high-scoring segment pair (HSP), not necessarily a distinct subject. A query can have many hits, and each hit can contain several HSPs. Search and filter the table; select a row or click **View** to inspect it. The previous/next hit controls navigate distinct hits rather than successive HSP rows. Select another HSP in the inspector to compare segments from the same hit.

Drag the horizontal divider to resize the table and inspector. Use **Maximize inspector** for detailed inspection; restore the split view to return to the table. The global sidebar toggle beside the application title hides or restores task controls. The three inspector views are explained in the [visualization guide](alignment-visualization.md).

## Explore taxonomy

Open **Taxonomy** when matching annotations are available. Compare reference database composition with alignment-hit composition; use the recorded search-filter baseline when appropriate. Explore treemap clades, rank summaries and matching HSP subsets. Sequence counts and HSP counts are not organism abundance estimates. Unresolved assignments are excluded from treemap tiles. Export summaries and subsets as TSV.

## Save results and preferences

Use **Export results** above the table for complete results or configurable HTML reports. Use the inspector's Export menus for the selected alignment or current graphic. Save **Search strategy** (JSON) and **Job report** (YAML) from the search panel for reproducibility; neither substitutes for the alignment XML. See [exports](exports.md).

Under **Settings**, configure visible columns, page size, percentage bars and visualization defaults. **Save and apply settings** applies and persists these values. **Restore defaults** resets the settings. Quick changes in the inspector apply to the session; save settings explicitly to retain defaults for future sessions.
