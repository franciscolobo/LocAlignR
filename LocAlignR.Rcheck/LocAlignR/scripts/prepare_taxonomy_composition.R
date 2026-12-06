#!/usr/bin/env Rscript
# Explicit migration; never downloads, reindexes or changes the registry.
args <- commandArgs(trailingOnly=TRUE)
if (length(args)>1L) stop('Usage: Rscript prepare_taxonomy_composition.R [REGISTRY_PATH]')
script <- sub('^--file=','',grep('^--file=',commandArgs(),value=TRUE)[1])
inst <- dirname(dirname(normalizePath(script,winslash='/',mustWork=TRUE)))
for (f in c('19_taxonomy_duckdb.R','13_taxonomy.R','14_taxonomy_build.R','20_taxonomy_composition.R'))
  source(file.path(inst,'app','R',f))
registry <- if(length(args)) args[1] else file.path(tools::R_user_dir('LocAlignR','config'),'user_dbs.yml')
entries <- yaml::read_yaml(registry)
seen <- list(); failures <- character()
for (name in names(entries)) {
  e <- entries[[name]]
  if (!isTRUE(e$has_taxonomy)) next
  tryCatch({
    map <- normalizePath(e$taxonomy_map_path,winslash='/',mustWork=TRUE)
    snap <- normalizePath(e$taxonomy_dir,winslash='/',mustWork=TRUE)
    e$taxonomy_map_path <- map; e$taxonomy_dir <- snap
    total <- localignr_composition_registered_total(e)
    if (!is.null(seen[[map]])) {
      if (!identical(seen[[map]],list(snap=snap,total=total))) stop('Shared map has conflicting registry provenance.')
      message('Shared composition: ',name)
    } else {
      path <- localignr_composition_build(map,snap,total)
      seen[[map]] <- list(snap=snap,total=total)
      message('Ready: ',name,' -> ',path)
    }
  },error=function(err) {
    message('FAILED: ',name,': ',conditionMessage(err)); failures <<- c(failures,name)
  })
}
if (length(failures)) stop('Composition migration failed for: ',paste(failures,collapse=', '))
message('PASS: ',length(seen),' unique taxonomy composition database(s).')
