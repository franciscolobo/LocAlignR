# Phase 6E: packaging candidate 0.4.0

## Decisions
- Keep existing R startup packages and shinybusy (still attached); remove unused rappdirs from DESCRIPTION and both recipes. Leave deeper pruning for later.
- Keep rsvg/png optional for source installations; install both in official Conda runtimes. Keep DuckDB in the standard recipe and the existing separately provisioned, checksum-pinned CRAN binary on Windows. Do not add Conda BLAST/DIAMOND to the Windows recipe.
- Reset build numbers to 0 for new version. Never overwrite 0.3.0 packages. Preserve Windows LMDB setting and upstream engine checksums. Recipe license_file now points to LICENSE.md (full MIT text from Phase 6A.1); verify that file exists in local checkout before building.
- Stable installation instructions remain unchanged until distribution is validated. Legacy Conda workflow is no longer triggered on tags; use manual CLI builds below, not the legacy workflow (its version rewriting and runner selection need separate review).

## Preflight (repository root, macOS)

```sh
git diff --check
test -f LICENSE.md
conda activate localignr-build
conda create --dry-run --platform win-64 -n localignr-win-solve \
  --override-channels --strict-channel-priority \
  -c conda-forge -c bioconda -c franciscolobo \
  'r-base=4.5' r-rsvg r-png r-dbi
```

Stop if the solver fails. This is a partial dependency preflight, not a complete Windows runtime solve. Build the standard recipe and Windows recipe sequentially:

```sh
for recipe_dir in recipe recipe-windows; do
  conda-build "$recipe_dir" --no-anaconda-upload --override-channels \
    -c conda-forge -c bioconda -c franciscolobo || break
  conda-build "$recipe_dir" --output --override-channels \
    -c conda-forge -c bioconda -c franciscolobo || break
done
```

Record the actual paths printed, do not guess build hashes. Run R CMD build/check and tests separately in the source checkout. Test the standard local artifact in a fresh environment, specifying the actual archive path along with the channels (if the solver rejects mixing archive paths and names, use the local build channel and exact build string). Test the Windows package in a fresh Windows runtime with the installed graphics smoke test. Do not publish until the candidate builds and tests pass. Anaconda upload and clean installer tests are a subsequent step; the installer currently resolves the main-channel 0.4.0 package, so it cannot exercise the candidate end-to-end until that package is reachable.

## Clean-install checklist
- Correct version and environment; no mixed Conda package variants.
- Installed graphic smoke test, real SVG/PDF/PNG exports, all seven search programs.
- Curated Swiss-Prot and taxonomy, custom database building, registry preservation, upgrade and uninstall behavior.
- macOS arm64, macOS x86_64, Windows x86_64; Linux Conda runtime if available. Only claim platforms actually tested.

## Validation limits
Static preparation only; R, Conda and Inno Setup are not available in this execution environment. No packages built or uploaded, no installers compiled. Local source compliance changes were not included in archived baseline; retain them and verify LICENSE.md. Compare every replacement with the current checkout before committing.
