# Mandatory curated database provisioning and post-install verification.
# Run only with LocAlignR closed. Never delete existing databases or user entries.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L, nzchar(args[[1L]]))
stopifnot(packageVersion("LocAlignR") == package_version("0.3.0"))
root <- system.file(package = "LocAlignR", mustWork = TRUE)
registry <- file.path(tools::R_user_dir("LocAlignR", "config"), "user_dbs.yml")
manifest <- file.path(root, "extdata", "db_manifest-taxonomy.json")
parent <- args[[1L]]
dir.create(parent, recursive = TRUE, showWarnings = FALSE)
parent <- normalizePath(parent, winslash = "/", mustWork = TRUE)
local({
  for (f in c("19_taxonomy_duckdb.R", "20_taxonomy_composition.R",
              "13_taxonomy.R", "14_taxonomy_build.R", "18_curated_taxonomy.R"))
    sys.source(file.path(root, "app", "R", f), envir = environment())
  m <- jsonlite::read_json(manifest)
  matches <- Filter(function(d) identical(d$id, "uniprot_sprot"), m$databases)
  stopifnot(length(matches) == 1L)
  d <- matches[[1L]]
  base <- d$post_download$register$name
  keys <- paste0(base, c("_blast", "_diamond"))
  dest_name <- paste0(d$id, "-", d$version)
  # The shared backend deliberately refuses an existing destination. A fresh
  # sibling directory lets it publish a validated replacement without deleting
  # the previous database or changing the registry before successful indexing.
  if (file.exists(file.path(parent, dest_name))) {
    parent <- tempfile("reinstall-", tmpdir = parent)
    stopifnot(dir.create(parent))
  }
  message("Database registry: ", registry)
  message("Provisioning required Swiss-Prot in: ", parent)
  destination <- localignr_curated_install(manifest, parent, registry)
  norm <- function(p) normalizePath(p, winslash = "/", mustWork = TRUE)
  stopifnot(identical(norm(destination), norm(file.path(parent, dest_name))))
  entries <- yaml::read_yaml(registry)
  stopifnot(all(keys %in% names(entries)))
  for (engine in c("blast", "diamond")) {
    e <- entries[[paste0(base, "_", engine)]]
    stopifnot(isTRUE(e$has_taxonomy), isTRUE(e$has_metadata),
              identical(e$source, "curated"), identical(e$backend, engine),
              identical(e$version, d$version), identical(e$taxonomy_source, "NCBI"),
              identical(norm(dirname(e$path)), norm(destination)),
              identical(norm(e$taxonomy_map_path), norm(file.path(destination, "sequence_taxid.tsv"))),
              file.exists(e$metadata_path), localignr_taxonomy_validate(e$taxonomy_dir))
    if (engine == "diamond") stopifnot(file.exists(e$path))
    tool <- if (engine == "blast") "blastdbcmd" else "diamond"
    bin <- LocAlignR::localignr_find_tool(tool, if (engine == "blast") "LOCALIGN_BLASTDBCMD" else "LOCALIGN_DIAMOND")
    result <- processx::run(bin, if (engine == "blast") c("-db", e$path, "-info") else c("dbinfo", "--db", e$path), error_on_status = TRUE)
    message(result$stdout)
    comp <- localignr_composition_connect(e$taxonomy_map_path, e$taxonomy_dir, verify_map = TRUE)
    tryCatch(stopifnot(comp$metadata$mapped_sequences > 0), finally = DBI::dbDisconnect(comp$con, shutdown = TRUE))
    message("PASS: ", engine, " taxonomy-aware Swiss-Prot registry, native index and composition")
  }
  message("PASS: mandatory Swiss-Prot provisioning completed for both engines")
})
