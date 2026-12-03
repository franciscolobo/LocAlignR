# Install the tested Windows binary in the dedicated Conda R library.
# Run each mode in a fresh Rscript process; never replace a loaded DLL.
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) || !args[1L] %in% c("probe", "install", "validate")) {
  stop("Usage: install_duckdb.R probe MARKER | install ZIP | validate")
}
mode <- args[1L]
stopifnot(length(args) == if (mode == "validate") 1L else 2L)
if (.Platform$OS.type != "windows" || R.version$arch != "x86_64" ||
    R.version$major != "4" || !startsWith(R.version$minor, "5.")) {
  stop("DuckDB binary requires Windows x86-64 and R 4.5.x")
}
normalize <- function(p) tolower(normalizePath(p, winslash = "/", mustWork = TRUE))
prefix <- Sys.getenv("CONDA_PREFIX")
stopifnot(nzchar(prefix), startsWith(normalize(.Library), paste0(normalize(prefix), "/")))
.libPaths(c(.Library, .libPaths()))
stopifnot(requireNamespace("DBI", quietly = TRUE))
expected <- package_version("2.0.1")
sha <- "01d190b3f61595b8ca6481a0f2dfd9c000d346b860a60cccebf3100771a6ee59"
validate <- function() {
  path <- find.package("duckdb", lib.loc = .Library, quiet = TRUE)
  stopifnot(length(path) == 1L, packageVersion("duckdb", lib.loc = .Library) == expected)
  loadNamespace("duckdb", lib.loc = .Library)
  stopifnot(identical(normalize(getNamespaceInfo(asNamespace("duckdb"), "path")), normalize(path)))
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE), add = TRUE)
  stopifnot(DBI::dbGetQuery(con, "SELECT 42 AS result")$result[[1L]] == 42)
  message("PASS: DuckDB ", expected, " at ", path)
}
if (mode == "probe") {
  ok <- tryCatch({ validate(); TRUE }, error = function(e) {
    message("DuckDB needs installation: ", conditionMessage(e)); FALSE
  })
  if (ok) writeLines("validated", args[2L])
} else if (mode == "install") {
  archive <- normalizePath(args[2L], mustWork = TRUE)
  stopifnot(identical(tolower(digest::digest(file = archive, algo = "sha256")), sha))
  install.packages(archive, repos = NULL, type = "win.binary", lib = .Library,
                   dependencies = FALSE)
  stopifnot(packageVersion("duckdb", lib.loc = .Library) == expected)
} else {
  validate()
}
