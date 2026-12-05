#!/usr/bin/env Rscript
# Explicit one-time migration. Never downloads a taxonomy snapshot.
script <- sub('^--file=', '', grep('^--file=', commandArgs(), value = TRUE)[1L])
inst <- dirname(dirname(normalizePath(script, winslash = '/', mustWork = TRUE)))
source(file.path(inst, 'app/R/19_taxonomy_duckdb.R'))
source(file.path(inst, 'app/R/13_taxonomy.R'))
args <- commandArgs(trailingOnly = TRUE)
if (!length(args)) {
  args <- list.dirs(localignr_taxonomy_root(), full.names = TRUE, recursive = FALSE)
  args <- args[grepl('^ncbi-[0-9]{8}T[0-9]{6}Z-[a-f0-9]{16}$', basename(args))]
}
if (!length(args)) stop('No existing NCBI taxonomy snapshots found.')
for (directory in args) {
  if (!localignr_taxonomy_validate(directory)) stop('Invalid native taxonomy snapshot: ', directory)
  print(system.time(path <- localignr_taxonomy_db_build(directory)))
  index <- localignr_taxonomy_db_connect(directory)
  print(localignr_taxonomy_get_nodes('1', index))
  localignr_taxonomy_db_close(index)
  message('Ready: ', path)
}
