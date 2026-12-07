# LocAlignR

![LocAlignR](docs/logo/localign_hexagonal_logo.png)

**LocAlignR** is a free, open-source, cross-platform R/Shiny application for biological sequence alignment. It provides a graphical interface for searching local sequence databases with BLAST and DIAMOND, managing taxonomy-aware databases, exploring alignments and taxonomic composition, and exporting results.

Local searches run on your computer, without sending query sequences to a remote alignment service. Optional remote BLAST searches are also supported.

LocAlignR was inspired by [Shiny_BLAST](https://github.com/ScientistJake/Shiny_BLAST).

> **Version 0.4.0.** This release introduces an integrated alignment exploration workspace, publication-quality graphical exports and configurable offline reports. See [release notes](NEWS.md) and [validation results](docs/scientific-validation.md).

## Features

- BLAST+: `blastp`, `blastn`, `blastx`, `tblastn` and `tblastx`.
- DIAMOND: `blastp` and `blastx` against protein databases.
- Paste sequences or upload FASTA files; load existing alignment XML files.
- Configure search parameters and save or reload search strategies.
- Build local BLAST and DIAMOND databases with optional metadata and manage them in the database registry.
- Native inclusion and exclusion of taxa in searches against taxonomy-aware local BLAST and DIAMOND databases.
- Build taxonomy-aware databases using UniProt `OX=` fields, a single NCBI TaxID, or a sequence-to-TaxID mapping.
- Shared NCBI taxonomy snapshots and persistent DuckDB-backed taxonomy and database composition.
- Database-aware taxon selection by scientific name, synonym or TaxID, with multiple selections and filter previews.
- Explore one row per HSP in a filterable table with a resizable alignment inspector, configurable columns and persistent display preferences.
- Inspect colored pairwise alignments, query-centric HSP overviews, connecting ribbons and endpoint dot plots; highlight individual HSPs and inspect translated reading frames.
- Load compatible concatenated BLAST XML documents and preserve separate query iterations.
- Compare database and alignment-hit composition using interactive, nested taxonomic treemaps; explore rank summaries, lineage hierarchies and matching alignment subsets.
- Export complete HSP tables (CSV, TSV, Excel), XML, scoped offline HTML reports, selected HSP text/FASTA, and standalone SVG, PDF and PNG graphics (conversion dependencies included in the official Conda distributions). Save JSON search strategies and YAML job summaries.
- Inspect tool availability and runtime paths in the **Diagnostics** tab.


## Screenshots

### Integrated alignment workspace

Explore search results and inspect individual HSPs using interactive, colored pairwise alignments.

![Integrated alignment workspace](docs/screenshots/alignment-workspace.png)

### HSP overview

Visualize the distribution, coverage and orientation of local alignments across a query sequence.

![HSP overview](docs/screenshots/hsp-overview.png)

### Alignment architecture

Explore the correspondence between aligned regions of query and subject sequences using connecting ribbons.

![Alignment architecture](docs/screenshots/alignment-architecture.png)

### HSP dot plot

Examine the relative positions and orientations of local alignments.

![HSP dot plot](docs/screenshots/hsp-dotplot.png)

### Taxonomic composition

Explore and compare the taxonomic composition of reference databases and alignment results using interactive treemaps.

![Taxonomic composition](docs/screenshots/taxonomy-composition.png)

## Installation

Download the version 0.4.0 installers from [GitHub Releases](https://github.com/franciscolobo/LocAlignR/releases). Verify the downloaded file against the SHA-256 checksum supplied with the release.

| Platform | Recommended installation |
| --- | --- |
| Windows (x86-64; Windows 10 version 1809 or later / Windows 11) | `LocAlignR-0.4.0-Windows-x86_64-Setup.exe` |
| macOS Apple Silicon | `LocAlignR-0.4.0-macOS-arm64.zip` |
| macOS Intel | `LocAlignR-0.4.0-macOS-x86_64.zip` |
| Linux | Conda (see below) |

The Windows x86-64 and Apple Silicon installers were tested natively. Intel macOS and Linux native runtime testing has not been confirmed.

Internet access is required for installation and reference database downloads. Allow sufficient disk space for the runtime and your sequence databases.

### Windows

1. Download the Windows installer and its checksum from the release page.
2. Run the installer. It reuses a suitable Conda installation or provisions a private Miniforge installation, creates a dedicated environment, and downloads checksum-verified official BLAST and DIAMOND binaries.
3. Choose a destination for the required taxonomy-aware UniProtKB/Swiss-Prot database, and optionally select a desktop shortcut. The installer downloads, builds, validates and registers both BLAST and DIAMOND indexes automatically.
4. Launch LocAlignR from the Start menu or the desktop shortcut.

Administrator privileges are not required by the installer itself. Institutionally managed computers may impose additional restrictions. Windows installers are currently unsigned; SmartScreen may warn or block execution. Verify the checksum and contact your IT administrator if execution is blocked. Do not disable institutional security controls.

### macOS

Download and extract the macOS installer ZIP appropriate for your Mac. Open **LocAlignR Installer.app** and follow the Terminal prompts. The installer provisions Conda if necessary, installs the runtime and offers optional database provisioning and a launcher in `~/Applications`.

#### macOS security warning

The macOS installer is currently distributed without Apple Developer ID signing and notarization. Consequently, macOS may display the following warning when opening the downloaded installer:

- Apple could not verify “LocAlignR Installer” is free of malware that may harm your Mac or compromise your privacy.

After verifying the downloaded archive against the published SHA-256 checksum:

1. Click **Done**.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the **Security** section.
4. Click **Open Anyway** next to the message concerning LocAlignR Installer.
5. Confirm your decision and proceed with the installation.

This authorizes the specific installer without disabling macOS security protections globally.

On institutionally managed computers, this option may be unavailable. Contact your IT administrator if installation is restricted.

For additional information, consult [Apple's official documentation](https://support.apple.com/en-us/102445).

### Linux / manual Conda installation on macOS

With Conda or Miniforge available, run:

```bash
conda create -n localignr -y --override-channels --strict-channel-priority \
  -c conda-forge -c bioconda -c franciscolobo \
  r-localignr=0.4.0
conda activate localignr
R -e 'LocAlignR::run_app()'
```

On Windows, use the graphical installer rather than the standard `r-localignr` Conda package. The separate `r-localignr-windows` package is an installer component and does not provision the alignment engines by itself.

See [installation and troubleshooting](docs/installation.md) for further details.

## Quick start

1. Launch LocAlignR and check the **Diagnostics** tab.
2. If you have not installed a reference database, open **Build local sequence database**, select a FASTA file, choose a database name, molecule type, backend and output directory, then build the database. DIAMOND accepts protein databases only.
3. In the alignment panel, paste a query sequence or upload a FASTA file. Choose the aligner, program and a compatible local database.
4. Set the e-value and any advanced parameters. For a taxonomy-aware local database, optionally select **Include taxa** or **Exclude taxa**, choose taxa and review the filter preview. Run the search.
5. Explore the results table and select a hit to inspect its alignment. Use **Export results** for complete results or a scoped HTML report; use the inspector Export menus for the selected HSP or graphic. The search panel Downloads section saves the search configuration and job summary.
6. Open the **Taxonomy** tab to compare database and hit composition, explore clades and export rank summaries or matching HSPs.

Example FASTA files are available in [docs/test-data](docs/test-data/).

## Reference databases

LocAlignR does not bundle large sequence databases. Build your own from FASTA files or install the taxonomy-aware UniProtKB/Swiss-Prot dataset. Provisioning is mandatory in the Windows installer and optional in the macOS installer; manual Conda users can provision it using the instructions in [docs/installation.md](docs/installation.md).

The [taxonomy-aware manifest](inst/extdata/db_manifest-taxonomy.json) identifies the 2026-11-27 Swiss-Prot dataset ([Zenodo record](https://doi.org/10.5281/zenodo.24686474)), including sequence metadata and TaxID maps. The provisioning workflow verifies the sequence archive checksum, prepares or reuses shared NCBI taxonomy resources, resolves merged TaxIDs, constructs BLAST and DIAMOND indexes locally, and registers them after validation. Sequences with unresolved taxonomy remain in the curated database; taxonomy coverage is reported separately.

The **Databases** tab shows registered databases and their on-disk status. Registry data and sequence databases are stored separately from the application runtime. Existing non-taxonomy databases remain usable for ordinary searches.

## Taxonomy-aware analysis

To build a taxonomy-aware database, select **Build taxonomy-aware database** in the database-building panel. Supply valid NCBI TaxIDs for every sequence using one of the three assignment methods. For an uploaded mapping, provide a tab-separated file with header `id` and `taxid` and identifiers matching the FASTA exactly. DIAMOND supports protein databases only.

For local taxonomy-aware searches, select inclusion or exclusion mode and one or more taxa. The picker is restricted to represented taxa and their ancestors, and counts include descendants. Remote BLAST does not support this filtering workflow.

In the **Taxonomy** tab, compare the full database or the eligible mapped sequences under the recorded search filter against the returned hits. Treemap tiles can represent unique sequences, represented species-ranked nodes or observed terminal nodes. Hover for counts and click named tiles to explore clades. Rank summaries can count unique subjects, HSPs or distinct identified TaxIDs. These summaries describe sequence or hit composition, not organism abundance. Unresolved assignments are excluded from treemap tiles.

## Documentation

| Guide | Contents |
| --- | --- |
| [User guide](docs/user-guide.md) | Run searches, load XML, explore results and save preferences |
| [Alignment visualization](docs/alignment-visualization.md) | Pairwise, overview, architecture and coordinate interpretation |
| [Exports](docs/exports.md) | Formats, scope, graphical exports and report limits |
| [Database management](docs/database-management.md) | Custom databases, metadata, taxonomy and registry |
| [Troubleshooting](docs/troubleshooting.md) | Installation, searches, XML, annotation and exports |
| [Developer guide](docs/developer-guide.md) | Source layout, tests and release workflow |
| [Scientific validation](docs/scientific-validation.md) | Test design, observed results and limitations |
| [Installation](docs/installation.md) | Version 0.4.0 installation and troubleshooting |
| [Release notes](NEWS.md) | Version 0.4.0 and previous release notes |

## Privacy and offline use

Local BLAST and DIAMOND searches can run offline after the required software and databases are installed. The special BLAST database selections `nr` and `nt` initiate remote BLAST searches and transmit query sequences to NCBI. Do not select them for confidential data. Installation, reference database downloads and initial retrieval of taxonomy resources require network access. Diagnostic logs can contain local paths and environment information; review logs before sharing them.

## Citation, license and support

Please cite LocAlignR using [CITATION.cff](CITATION.cff) or `citation("LocAlignR")` in R. The project is distributed under the [MIT License](LICENSE.md); external alignment engines and their dependencies retain their own licenses.

Report problems or request features through [GitHub Issues](https://github.com/franciscolobo/LocAlignR/issues). See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution guidelines.

Developer documentation: [build automation](docs/BUILD-AUTOMATION.md) and [Windows installer build instructions](installers/windows/BUILD.md).
