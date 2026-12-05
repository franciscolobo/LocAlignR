# Windows installer

LocAlignR uses `r-localignr-windows` and downloads official BLAST+ 2.17.0 and DIAMOND 2.2.8 at installation time, verifying their SHA-256 checksums. No custom Conda channel for native alignment engines is required. See [BUILD.md](BUILD.md) for developer instructions and [user installation documentation](../../docs/installation.md) for installation and uninstallation.

The production installer uses `%LOCALAPPDATA%\LocAlignR`. Development builds use `%LOCALAPPDATA%\LocAlignR-upstream-test` and a separate application identifier. The mandatory taxonomy-aware Swiss-Prot installation uses the installed package manifest `extdata/db_manifest-taxonomy.json` and shared R provisioning backend. No legacy manifest is embedded. Windows v0.3.0 uses R 4.5 and checksum-pinned CRAN DuckDB 2.0.1, installed outside Conda in the dedicated R library. The installer prepares and validates taxonomy mappings and builds both native indexes automatically.
