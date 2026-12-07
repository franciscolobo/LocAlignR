# Verify the installed package before downloading engines or provisioning databases.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) %in% c(1L, 2L),
          length(args) == 1L || identical(args[[2L]], "package-only"))
expected <- args[[1L]]
normalize <- function(p) tolower(normalizePath(p, winslash = "/", mustWork = TRUE))
prefix_raw <- Sys.getenv("CONDA_PREFIX")
stopifnot(nzchar(prefix_raw))
prefix <- normalize(prefix_raw)
stopifnot(startsWith(normalize(.Library), paste0(prefix, "/")))
.libPaths(c(.Library, .libPaths()))
root <- find.package("LocAlignR", lib.loc = .Library)
stopifnot(startsWith(normalize(root), paste0(prefix, "/")))
actual <- as.character(packageVersion("LocAlignR", lib.loc = .Library))
if (!identical(actual, expected)) {
  stop("Wrong LocAlignR version: expected ", expected, ", installed ", actual)
}
suppressPackageStartupMessages(library(LocAlignR, lib.loc = .Library))
stopifnot(identical(normalize(getNamespaceInfo(asNamespace("LocAlignR"), "path")), normalize(root)))
# Check installed UI and server files, not the source checkout.
markers <- list(
  "app/ui/main_tabs.R" = c('"Taxonomy"', "taxonomy_treemap_db", "taxonomy_treemap_hits"),
  "app/ui/panel_run_aligner.R" = c("taxonomy_search_mode", "taxonomy_search_ids", "taxonomy_filter_preview"),
  "app/R/91_databases.R" = c("has_taxonomy", "Has taxonomy"),
  "app/server.R" = c("taxonomy_filter_preview", "taxonomy_treemap_db")
)
for (f in names(markers)) {
  path <- file.path(root, f)
  if (!file.exists(path)) stop("Missing installed file: ", path)
  text <- paste(readLines(path, warn = FALSE), collapse = "\n")
  for (marker in markers[[f]]) {
    if (!grepl(marker, text, fixed = TRUE)) stop("Missing taxonomy UI marker in ", f, ": ", marker)
  }
}
message("PASS: LocAlignR ", actual, " and installed taxonomy UI at ", root)
source(system.file("scripts/check_graphics_install.R", package="LocAlignR", mustWork=TRUE))
if (length(args) == 2L) quit(save = "no", status = 0L)
for (tool in c('blastn','blastp','blastx','tblastn','tblastx','makeblastdb','blastdbcmd','diamond')) {
  p <- Sys.which(tool)
  stopifnot(nzchar(p),startsWith(tolower(normalizePath(p,winslash='/',mustWork=TRUE)),paste0(tolower(prefix),'/')))
  result <- processx::run(p,if(tool=='diamond') 'version' else '-version')
  cat(result$stdout,'\n')
}
stopifnot(requireNamespace('jsonlite',quietly=TRUE),requireNamespace('yaml',quietly=TRUE))

# Require the pinned binary in this runtime, not a personal R library.
stopifnot(packageVersion("duckdb", lib.loc = .Library) == package_version("2.0.1"))
loadNamespace("duckdb", lib.loc = .Library)
stopifnot(identical(normalizePath(getNamespaceInfo(asNamespace("duckdb"), "path"), winslash="/"),
                    normalizePath(find.package("duckdb", lib.loc=.Library), winslash="/")))
# Exercise installed taxonomy modules after checking upstream engines.
source(system.file("scripts/check_taxonomy_install.R", package="LocAlignR", mustWork=TRUE))
