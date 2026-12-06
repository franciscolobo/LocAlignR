# Scientific validation — 0.4.0 development

## Reproduce the integration suite

Use the repository root and an R environment with the required packages and BLAST/DIAMOND executables on PATH. The synthetic deterministic fixtures in `test_data/scientific_validation/` include protein and nucleotide queries and subjects; seed 62026. No real taxonomy is assigned. See [validation script instructions](../scripts/validation/README.md) for the exact fixture design and options.

```sh
Rscript scripts/validation/run_validation.R "$HOME/Downloads/LocAlignR-validation-new"
```

Use a new output directory. Inspect `summary.txt`, `validation.tsv`, `case_coverage.tsv`, `versions.txt`, per-program XML, logs, identity counts and exported files. Preserve them outside the repository for reproducibility. The suite checks all seven programs, concatenated XML, raw HSP values, native coordinates, orientation, coverage, selected HSP sequences and export/report scopes. The independent reference traversal uses XML XPath and the same XML library; mask-adjusted identity uses the reported midline as evidence, not independent retranslation.

## Observed results

Developer-reported Phase 6B.2 run (macOS Apple Silicon, R 4.5.2, December 6, 2026):

| Group | Passed |
| --- | ---: |
| BLAST blastn | 2197 |
| BLAST blastp | 1120 |
| BLAST blastx | 1804 |
| BLAST tblastn | 1321 |
| BLAST tblastx | 15073 |
| DIAMOND blastp | 1118 |
| DIAMOND blastx | 1802 |
| BLAST duplicate batch | 2155 |
| Case coverage | 10 |
| Setup | 3 |
| **Total** | **26603** |

No failed integration assertions were reported. The subsequent unit test run passed 1281 assertions with two failures caused by a caption wrapping across SVG text elements. The test assertion was corrected to normalize markup/whitespace; the developer confirmed successful rerun. Preserve the raw local logs for exact engine and package versions and final test totals.

A separate developer-reported real-world analysis of a de novo transcriptome assembly (~40,000 sequences) completed as expected. No formal timing, peak memory or scalability limit is claimed. Detailed benchmarking and presentation of this case are deferred to manuscript preparation.

## Limits

Assertion counts are not independent statistical observations. The suite does not recompute aligner scores, independently retranslate original nucleotide sequences, prove accuracy of taxonomy assignments, test every possible input, or establish browser pixel-perfect rendering. Excel checks representative endpoints and row counts, not every cell. GUI interactions and platform-specific installation still need final release checks. The results summarized here are reported local runs; raw validation logs are not bundled with this documentation update.
