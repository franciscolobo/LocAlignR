# BLAST concatenated XML compatibility

BLASTP 2.16.0+ produced 40 complete outfmt 5 documents in a single file
(979 query iterations, 10 threads, exit status 0). Iteration numbers restart
in each batch. A standard XML parser rejects the concatenated documents.

The shared `localignr_read_alignment_xml()` reader is used for BLAST, DIAMOND
and XML uploads. A valid single document is returned without renumbering.
If ordinary parsing fails, the reader recognizes declarations at the start
of a line, parses each batch independently, compares non-query headers,
and combines iterations in file order with global iteration numbers.
Original iteration query IDs, descriptions, hits and statistics are retained.
No-hit queries are retained in the tree even though the HSP results table
has no rows for them. Original source files are not modified.

The reader does not infer original FASTA order or deduplicate names. The
first document's query-level header is kept; incompatible non-query headers
are rejected. The normalized tree does not need the external NCBI DTD.
This is not a generic XML repair utility: malformed or truncated batches
are rejected. XML parser errors at either search or upload entry point are
reported as a Shiny notification without replacing current valid results.

No new dependency or change to BLAST threading options is required.

Validation: run `testthat::test_local('.', filter='alignment_xml_reader')`
and then the full suite. Load the preserved real XML and rerun the same
BLAST search. Synthetic fixtures include 40 batches and 979 iterations.
