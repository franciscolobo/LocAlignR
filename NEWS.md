# LocAlignR 0.4.0

- Added a resizable results workspace with synchronized HSP selection, previous/next hit navigation, configurable table columns and persistent display settings.
- Added colored pairwise alignments, query-centric HSP overview, connecting ribbons and endpoint dot plots.
- Added frame-aware coordinate interpretation for translated searches, midline-supported masked identity coloring and display modes for overlapping HSPs.
- Added complete CSV/TSV exports, selected HSP plain text and FASTA, SVG, PDF and PNG graphics, and configurable offline HTML reports. Legacy HTML remains available.
- Added compatible concatenated BLAST XML normalization and staged operation progress notifications.
- Expanded regression and scientific integration testing; improved temporary-file cleanup and package compliance.
- Both Conda packages now include PDF/PNG conversion dependencies and installed graphics smoke tests. The macOS installer derives archive names from the package version; Windows retains the validated upstream alignment engines, DuckDB provisioning and BLAST LMDB workaround.
- Corrected the Windows curated database provisioning interface to support the plan, prepare and finish stages.
- Validated the Apple Silicon and Windows x86-64 installers natively. Intel macOS and Linux native testing remains unconfirmed. Detailed performance benchmarking is deferred to manuscript preparation.

# LocAlignR 0.3.0

## Taxonomy-aware alignment and database management

- Added shared NCBI taxonomy resource management and persistent DuckDB taxonomy storage.
- Added taxonomy-aware local BLAST and DIAMOND database construction using UniProt OX fields, a single TaxID or a sequence-to-TaxID mapping.
- Added native inclusion and exclusion filters, database-aware scientific-name/synonym/TaxID autocomplete, multiple taxon selection and filter previews.
- Added taxonomy annotation of alignment hits, rank summaries, hierarchical exploration and TSV exports of summaries and matching HSP subsets.
- Added database-specific taxonomic composition and interactive comparative treemaps with full-database or recorded-filter baselines.
- Added taxonomy-aware Swiss-Prot (2026-11-27) provisioning, including merged TaxID resolution and explicit reporting of unresolved assignments.

## Installation and reliability

- Updated the Windows and macOS installers to use LocAlignR 0.3.0 and taxonomy runtime validation.
- Windows provisions Swiss-Prot automatically for both alignment engines; macOS provisioning remains optional.
- Windows uses official BLAST+ 2.17.0 and DIAMOND 2.2.8 and checksum-pinned CRAN DuckDB 2.0.1 with R 4.5.
- Mitigated a Windows BLAST v5 database-finalization crash by setting an initial LMDB mapping of 512 MiB during curated indexing.
- Improved native HTTPS download handling and Windows provisioning diagnostics.
- Fixed HTML tooltip escaping in alignment results and reports.
- Existing non-taxonomy databases remain usable.

## Earlier releases

See [release notes for 0.2.1](docs/RELEASE-NOTES-0.2.1.md) and [GitHub Releases](https://github.com/franciscolobo/LocAlignR/releases).
