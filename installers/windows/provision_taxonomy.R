# Installer adapter: use the installed package's authoritative manifest and backend.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L, nzchar(args[[1L]]))
root <- system.file(package = "LocAlignR", mustWork = TRUE)
registry <- file.path(tools::R_user_dir("LocAlignR", "config"), "user_dbs.yml")
message("Database registry: ", registry)
local({
  for (f in c("19_taxonomy_duckdb.R", "20_taxonomy_composition.R",
              "13_taxonomy.R", "14_taxonomy_build.R", "18_curated_taxonomy.R"))
    sys.source(file.path(root, "app", "R", f), envir = environment())
  localignr_curated_install(file.path(root, "extdata", "db_manifest-taxonomy.json"),
                            args[[1L]], registry)
})
