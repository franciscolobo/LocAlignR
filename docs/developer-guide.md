# Developer guide

[Contribution guidelines](../CONTRIBUTING.md) · [Build automation](BUILD-AUTOMATION.md)

## Application layout

The R package exposes the launcher and runtime helpers in `R/`. Shiny UI and server are under `inst/app/`; computational helpers are in `inst/app/R/`. Keep computational functions independent of Shiny where practical.

| Modules | Responsibility |
| --- | --- |
| 00–12 | Utilities, metadata, registry, legacy rendering, extraction, engines, parameters, strategies, preferences and job reports |
| 13–22 | Taxonomy resources, builds, filters, annotation, summaries, DuckDB and treemaps |
| 23–28 | Shared HSP model, pairwise, overview, workspace, architecture, navigation |
| 29–33 | XML normalization, graphics, data export, HTML report, progress |
| 90–91 | Diagnostics and database inspection |

`inst/app/ui/` contains task panels, tabs and settings; `inst/app/www/` contains browser assets. Preserve original XML values and sequence strings; interpret direction separately using the shared model. Use document-local query/hit/HSP indices rather than assuming identifiers are unique. Keep selection shared across views. Qualify Shiny validation calls to avoid namespace conflicts.

## Local development and tests

From repository root in a development R environment with dependencies installed:

```r
pkgload::load_all(".")
LocAlignR::run_app()
```

In a fresh session:

```r
testthat::test_local(".", reporter = "check")
```

For integration testing, see [scientific validation](scientific-validation.md). Run package checks from the repository root (ensure local database directories and generated artifacts are excluded by `.Rbuildignore`):

```sh
R CMD build .
# Replace PACKAGE_ARCHIVE with the exact filename printed by R CMD build.
R CMD check --no-manual PACKAGE_ARCHIVE
```

The earlier compliance check had zero errors/warnings and one NOTE related to dependency use inside the Shiny app; rerun for the release candidate. Keep external aligner validation separate from unit tests. Do not commit generated validation outputs or local databases.

## Release workflow

Maintain the source on GitHub, then build Conda packages and upload to the designated channel before building installers that consume the published runtime. Do not make installers depend on a GitHub development checkout. See [build automation](BUILD-AUTOMATION.md) and [Windows build](../installers/windows/BUILD.md). Those documents currently describe stable 0.3.0. Dependency review, optional graphic conversion availability, version pins, checksum generation and platform smoke tests are release-candidate tasks. Preserve stable 0.3.0 artifacts. Detailed performance benchmarking is deferred until manuscript preparation.
