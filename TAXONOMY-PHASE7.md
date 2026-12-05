# Phase 7 — Shared curated database provisioning

Adds two files only: `inst/app/R/18_curated_taxonomy.R` and `inst/scripts/provision_curated_taxonomy.R`. The latter will be available under `scripts/` in the installed R package. Existing installer manifests are deliberately unchanged.

Close LocAlignR before running. Activate the localignr environment. Use a separate test root and registry first:

```bash
TEST_ROOT=$(mktemp -d)
Rscript inst/scripts/provision_curated_taxonomy.R "$TEST_ROOT/databases" "$TEST_ROOT/user_dbs.yml" "$HOME/Downloads/uniprot_sprot_11_27_2026.tar.gz"
cat "$TEST_ROOT/user_dbs.yml"
ls -lh "$TEST_ROOT/databases/uniprot_sprot-2026-11-27"
```

Omit the last argument to test the Zenodo download. The existing local archive is never deleted. Shared NCBI snapshots are reused and retained. Temporary download/extraction/build files are removed on normal completion or R errors. A forced process termination can leave staging or lock directories; inspect them before manually removing them. Use a new test root on retry after success; existing destinations are deliberately rejected.

After validation, to register in the actual application (with LocAlignR closed):

```bash
REGISTRY=$(Rscript -e 'cat(file.path(tools::R_user_dir("LocAlignR", "config"), "user_dbs.yml"))')
Rscript inst/scripts/provision_curated_taxonomy.R "$HOME/LocAlignR-databases" "$REGISTRY" "$HOME/Downloads/uniprot_sprot_11_27_2026.tar.gz"
```

Replace the database root with your preferred location. This replaces only the two stable curated registry keys, backs up the prior registry and preserves prior database files. A non-curated entry with either key blocks provisioning. Both indexes are staged in the same versioned directory and registered together. No changes to the production registry are needed during the isolated test.

The original maps are cross-checked against all FASTA identifiers, OX fields and metadata; resolved maps are generated separately using the Phase 2 exact-ID convention for DIAMOND. Missing, deleted or inconsistent TaxIDs stop provisioning. BLAST validation compares the multiset of indexed TaxIDs to the resolved mapping; DIAMOND validation checks mapped sequence count, not every individual assignment. The existing taxonomy manager checks resource integrity but the two upstream taxonomy archives are not guaranteed to represent the same instant in time. Retain the source FASTA, metadata, original maps, canonical mapping, generated maps and provenance JSON for reproducibility. The download archive is discarded only when downloaded by this backend.

Test actual searches using the new curated entries, including inclusion/exclusion and mouseover annotations. The R runtime and engines were not available to execute this patch in the authoring environment. Windows registry replacement may fail on filesystems that disallow replacing a destination via rename; this fails closed rather than overwriting an existing registry non-atomically. Installer wiring, repeat-install handling and Windows validation follow in the next phase.
