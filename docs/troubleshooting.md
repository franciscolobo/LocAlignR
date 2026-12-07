# Troubleshooting

[Installation details](installation.md) · [User guide](user-guide.md)

| Symptom | What to check |
| --- | --- |
| Application does not launch | Verify installer checksum, runtime and launcher logs. Follow local IT policy; do not disable platform security. |
| Windows installer reports Conda exit code 1 | Read the full Inno Setup log; the error can originate in an R provisioning script invoked through Conda, even after successful package installation. Do not remove the environment or databases before diagnosing the failing stage. |
| Engine unavailable | Check Diagnostics for path and version; verify the executable in the runtime environment, not just the system shell. |
| Database unavailable | Verify registered prefix, index files, backend and molecule type in Databases. |
| Database build fails | Check FASTA, writable destination, free disk space, name conflicts and engine log. DIAMOND requires protein. |
| Windows curated BLAST build crashes | The Windows installer applies a process-local 512 MiB initial LMDB mapping workaround; consult setup log before retrying. |
| Taxonomy build fails | Check exact identifier mapping, complete valid TaxIDs and taxonomy resources. |
| No hits | Check input molecule type, compatible database, E-value and filters; no hits is a valid search outcome. |
| XML cannot load | Verify complete legacy BLAST-compatible XML; compatible concatenated documents are supported, malformed/truncated or incompatible documents are not repaired. |
| Wrong or absent annotation on imported XML | Do not associate an unrelated database; confirm the database used by the original search. |
| Multiple identical-looking hits | Each row is an HSP; compare query iteration, hit and HSP number. |
| Overlapping ribbons | Use Highlight selected or Selected only, or switch to the endpoint dot plot. |
| PDF or PNG unavailable | Official 0.4.0 Conda packages include rsvg and png. Verify these packages in the actual app environment; SVG requires neither. |
| Large report or graphic | Reduce report scope or sections, overview hit limit, or PNG width/DPI. |
| Filtered report fails | Open the results table and allow filters to synchronize before exporting. |

To report an issue, include the LocAlignR version, platform, R and engine versions, exact steps, expected and observed behavior, and a minimal nonconfidential FASTA/XML reproducer when possible. Review logs for private paths or sequences before sharing. The R helper `LocAlignR::localignr_log_file()` identifies the startup log. Report reproducible issues through [GitHub Issues](https://github.com/franciscolobo/LocAlignR/issues).
