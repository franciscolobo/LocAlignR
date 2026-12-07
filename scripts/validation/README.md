# Phase 6B: scientific validation

Run from the LocAlignR repository root with the same R and external tools used by the application. This is an integration test, not a requirement for `R CMD check`. No database registry or real user preferences are read or modified. External tools are resolved on PATH; R dependencies are checked up front. All outputs are written to a **new** directory, not to the installed app. On Windows, the known BLAST LMDB map size workaround is applied to the validation process if not already configured.

```sh
Rscript scripts/validation/run_validation.R "$HOME/Downloads/LocAlignR-validation-6B"
```

Choose an unused path for each run. Missing executables and command failures are recorded as FAIL. The command exits nonzero if any check fails. A failure of an intended-case observation can mean the aligner did not produce that case (e.g., alternative HSP splitting), not necessarily an app defect. Inspect `case_coverage.tsv`, `validation.tsv`, `summary.txt`, `versions.txt`, and per-program `search.log` and `alignment.xml`. Generated CSV, TSV, Excel, XML, five scoped HTML reports, and representative SVGs are retained for inspection. The full output directory may be larger than the FASTA fixtures. Do not commit generated output directories.

## Manual GUI validation

The files are in `test_data/scientific_validation/`. They are synthetic and deterministic (generator seed 62026), not natural proteins or genomes. Build a protein BLAST database from `protein_subjects.faa`, a nucleotide BLAST database from `nucleotide_subjects.fna`, and a DIAMOND protein database from `protein_subjects.faa`. Give each database a unique validation name. For each search choose the corresponding query FASTA:

| Aligner | Program | Query | Database |
|---|---|---|---|
| BLAST | blastp | protein_queries.faa | protein |
| BLAST | blastn | nucleotide_queries.fna | nucleotide |
| BLAST | blastx | nucleotide_queries.fna | protein |
| BLAST | tblastn | protein_queries.faa | nucleotide |
| BLAST | tblastx | nucleotide_queries.fna | nucleotide |
| DIAMOND | blastp | protein_queries.faa | DIAMOND protein |
| DIAMOND | blastx | nucleotide_queries.fna | DIAMOND protein |

Use E-value 1e-8, up to 20 targets; for DIAMOND allow multiple HSPs if the UI supports that option. The scripted search uses a single thread, blastn task `blastn` and disables DUST for blastn; exact HSP splitting can differ from GUI defaults. Inspect exact, partial and gapped matches; select `q_two_domains` against `s_reordered` to inspect multiple local matches and reordered domains. Select `q_reverse_frame2` and `s_reverse_frame2` to inspect reverse orientation and negative frames. The exact pair `q_exact` / `s_exact` has 150 identical amino acids (or 450 identical nucleotides). For reverse complement of the exact coding sequence, the expected translated query frame is -2; the forward padded sequence encodes the same protein in +2. No-hit query is designed to be unrelated, not guaranteed under arbitrary search parameters. Verify displayed pairwise text, HSP overview, architecture, dot plot, and exports. Synthetic sequences have no real taxonomic assignments; this is not a validation of taxonomy accuracy.

For the batch reader, upload the generated `BLAST_blastp/duplicate_batch.xml`. This deliberately repeats real XML twice, retaining duplicate query descriptions and accession identifiers. Verify that the same hit in each duplicate query is separately selectable. If available, independently test the original 979-query multibatch XML from prior work; it is not bundled here.

## Validation coverage and limits

The reference traversal uses direct XML XPath, independently of LocAlignR's index and extraction functions, but uses the same XML library. It checks all HSP fields, counts, exact numeric scores/E-values, identity and gaps derived from residue strings, native coordinate mapping, per-hit coverage, FASTA, pairwise rendered residue text, export rows, report scopes, and representative SVG membership. It does not independently recalculate BLAST scoring statistics, align sequences again, verify pixel-perfect graphics, test browser interaction, or guarantee every edge case occurs in every aligner. Missing coverage cases are reported as failures, and cases omitted by an aligner are not claimed as validated. Excel checks row count and representative coordinates rather than every cell. The generated report/figure files are available for manual inspection. Existing regular unit tests remain unchanged. No application source files or package dependency declarations are modified.

The four FASTA files are already included; Python is not needed for validation. To regenerate the exact fixtures with Python 3 (standard library only):

```sh
python3 scripts/validation/generate_validation_data.py
```
