#!/usr/bin/env Rscript
# CLI: database-root registry-path [local-archive]
args <- commandArgs(trailingOnly=TRUE)
if (!length(args) %in% c(2L,3L)) stop("Usage: Rscript provision_curated_taxonomy.R DATABASE_ROOT REGISTRY_PATH [LOCAL_ARCHIVE]")
script <- sub("^--file=","",grep("^--file=",commandArgs(),value=TRUE)[1])
inst <- dirname(dirname(normalizePath(script,winslash="/",mustWork=TRUE)))
for (f in c("19_taxonomy_duckdb.R","20_taxonomy_composition.R","13_taxonomy.R","14_taxonomy_build.R","18_curated_taxonomy.R")) source(file.path(inst,"app","R",f))
localignr_curated_install(file.path(inst,"extdata","db_manifest-taxonomy.json"),args[1],args[2],if(length(args)==3L) args[3] else NULL)
