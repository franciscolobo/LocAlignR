suppressPackageStartupMessages(library(LocAlignR))
expected <- commandArgs(trailingOnly=TRUE)
stopifnot(length(expected)==1L, as.character(packageVersion('LocAlignR')) == expected)
cat('LocAlignR R version:', as.character(packageVersion('LocAlignR')), '\n')
prefix <- normalizePath(Sys.getenv('CONDA_PREFIX'), winslash='/', mustWork=TRUE)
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
