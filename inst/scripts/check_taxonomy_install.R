# Installed-package smoke test: no network, registry or persistent user data.
local({
  stopifnot(requireNamespace("DBI", quietly=TRUE), requireNamespace("duckdb", quietly=TRUE))
  root <- system.file(package="LocAlignR", mustWork=TRUE)
  modules <- c("13_taxonomy.R", "14_taxonomy_build.R", "16_taxonomy_annotation.R",
    "17_taxonomy_summary.R", "18_curated_taxonomy.R", "19_taxonomy_duckdb.R",
    "20_taxonomy_composition.R", "21_taxonomy_picker.R", "22_taxonomy_treemap.R")
  for (f in modules) sys.source(file.path(root,"app","R",f), envir=environment())
  for (f in c("provision_curated_taxonomy.R","prepare_taxonomy_duckdb.R","prepare_taxonomy_composition.R"))
    stopifnot(file.exists(file.path(root,"scripts",f)))
  m <- jsonlite::read_json(file.path(root,"extdata","db_manifest-taxonomy.json"))
  stopifnot(identical(m$schema_version,"1.1"), length(m$databases)==1L,
    isTRUE(m$databases[[1]]$taxonomy$enabled),
    grepl("^[a-fA-F0-9]{64}$",m$databases[[1]]$files[[1]]$sha256))
  # The installed backend must be capable of opening a persistent database.
  check <- function() {
    d <- tempfile("localignr-installed-check-"); dir.create(d)
    on.exit(unlink(d,recursive=TRUE),add=TRUE)
    writeLines(c("1\t|\t1\t|\tno rank\t|","9606\t|\t1\t|\tspecies\t|"),file.path(d,"nodes.dmp"))
    writeLines(c("1\t|\troot\t|\t\t|\tscientific name\t|","9606\t|\tHomo sapiens\t|\t\t|\tscientific name\t|"),file.path(d,"names.dmp"))
    writeLines("999\t|\t9606\t|",file.path(d,"merged.dmp"))
    writeLines("42\t|",file.path(d,"delnodes.dmp"))
    files <- c("nodes.dmp","names.dmp","merged.dmp","delnodes.dmp")
    hashes <- setNames(vapply(file.path(d,files),localignr_taxonomy_sha256,"",USE.NAMES=FALSE),files)
    jsonlite::write_json(list(files=as.list(hashes)),file.path(d,"manifest.json"),auto_unbox=TRUE)
    localignr_taxonomy_db_build(d)
    map <- file.path(d,"sequence_taxid.tsv")
    writeLines(c("id\ttaxid","a\t9606"),map)
    localignr_composition_build(map,d,2)
    x <- localignr_composition_connect(map,d)
    on.exit(localignr_taxonomy_db_close(x),add=TRUE,after=FALSE)
    stopifnot(x$metadata$mapped_sequences==1, x$metadata$unresolved_sequences==1,
      localignr_composition_get(x,ids="1")$subtree_sequence_count==1)
  }
  check()
  message("PASS: installed taxonomy backend, manifest and composition smoke test.")
})
