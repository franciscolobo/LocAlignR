# Database management

[User guide](user-guide.md) · [Stable installation and provisioning](installation.md)

## Build a local database

Open **Build local sequence database**. Select Input FASTA for DB, optionally an associated metadata file, provide Database name and Title, choose Protein or Nucleotide and BLAST or DIAMOND. DIAMOND accepts protein databases only. Select a writable Output directory (a blank value uses the current working directory). Click Build database and inspect the Databases tab for registration and file status. Keep the source FASTA and metadata for reproducibility. BLAST and DIAMOND indexes are distinct; build the appropriate backend for each search. Registry records are stored separately from the runtime, and indexes need not reside in the application directory.

## Taxonomy-aware databases

Enable **Build taxonomy-aware database**. A new database name is required. Choose one assignment method:

- Extract UniProt OX= fields: every sequence must have a UniProt sp| or tr| identifier and an OX= field.
- Assign one NCBI TaxID to all sequences: appropriate only when all sequences genuinely share that assignment.
- Upload sequence-to-TaxID mapping: a TSV with exactly two columns and header `id` and `taxid`. Every FASTA identifier must match exactly.

Example (tab-separated):

```text
id	taxid
seq1	9606
seq2	10090
```

The custom taxonomy builder requires valid TaxIDs for every sequence. Shared NCBI resources are reused or downloaded if required. BLAST taxonomy indexing automatically enables Parse SeqIDs. Ordinary non-taxonomy databases remain usable. Curated Swiss-Prot provisioning is a separate workflow: unresolved assignments are retained and reported rather than silently removed.

## Search filters and composition

With a compatible local taxonomy-aware database, choose Include taxa or Exclude taxa and search by scientific name, synonym or NCBI TaxID. The picker offers represented taxa and ancestors, and counts include descendants. Multiple selections are supported. Review the preview before launching. Remote BLAST does not support this workflow.

In Taxonomy, compare all database sequences or eligible mapped sequences under the recorded filter against the returned hits. Treemaps can show unique sequences, represented species-ranked nodes or observed terminal nodes. Rank summaries can count unique subjects, HSPs or distinct identified TaxIDs. These denominators differ; use the same definition when comparing samples. A taxonomic assignment on a hit is not necessarily the taxonomy of its query.

## Curated resources and maintenance

See the [taxonomy manifest](../inst/extdata/db_manifest-taxonomy.json) and [installation guide](installation.md) for the published Swiss-Prot dataset and provisioning instructions. Preserve registry, source FASTA, metadata and taxonomy snapshot when moving or upgrading a runtime. Do not delete or relocate index files while searches are running. Verify database paths in Databases and engine versions in Diagnostics after changes.
