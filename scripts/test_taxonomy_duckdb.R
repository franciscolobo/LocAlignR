#!/usr/bin/env Rscript
# Exercise real persistent backend without network, registry, or native engines.
for (f in c('13_taxonomy.R','19_taxonomy_duckdb.R','16_taxonomy_annotation.R','17_taxonomy_summary.R'))
  source(file.path('inst/app/R',f))
main <- function() {
  d <- tempfile('taxonomy-duckdb-test-'); dir.create(d)
  on.exit(unlink(d,recursive=TRUE), add=TRUE)
  writeLines(c('1\t|\t1\t|\tno rank\t|','40674\t|\t1\t|\tclass\t|','9606\t|\t40674\t|\tspecies\t|','10090\t|\t40674\t|\tspecies\t|','123\t|\t9606\t|\tno rank\t|'),file.path(d,'nodes.dmp'))
  writeLines(c('1\t|\troot\t|\t\t|\tscientific name\t|','40674\t|\tMammalia\t|\t\t|\tscientific name\t|','9606\t|\tHomo sapiens\t|\t\t|\tscientific name\t|','9606\t|\thuman\t|\t\t|\tcommon name\t|','10090\t|\tMus musculus\t|\t\t|\tscientific name\t|','123\t|\tstrain\t|\t\t|\tscientific name\t|'),file.path(d,'names.dmp'))
  writeLines(c('998\t|\t999\t|','999\t|\t9606\t|'),file.path(d,'merged.dmp'))
  writeLines('42\t|',file.path(d,'delnodes.dmp'))
  files <- c('nodes.dmp','names.dmp','merged.dmp','delnodes.dmp')
  hashes <- setNames(vapply(file.path(d,files),localignr_taxonomy_sha256,'',USE.NAMES=FALSE),files)
  jsonlite::write_json(list(files=as.list(hashes)),file.path(d,'manifest.json'),auto_unbox=TRUE)
  stopifnot(inherits(try(localignr_taxonomy_index(d),silent=TRUE),'try-error'))
  path <- localignr_taxonomy_db_build(d); stamp <- file.info(path)$mtime
  stopifnot(identical(path, localignr_taxonomy_db_build(d)), identical(stamp,file.info(path)$mtime))
  idx <- localignr_taxonomy_index(d)
  on.exit(localignr_taxonomy_db_close(idx), add=TRUE, after=FALSE)
  stopifnot(identical(localignr_taxonomy_find('human',idx)$id,'9606'),
            identical(localignr_taxonomy_find('998',idx)$id,'9606'),
            nrow(localignr_taxonomy_find("' OR 1=1 --",idx))==0L,
            identical(localignr_taxonomy_lineages(c('998','42',NA,'123'),idx)$taxon_id,c('9606',NA,NA,'123')),
            identical(localignr_taxonomy_paths('123',idx)[[1]],c('1','40674','9606','123')),
            grepl('unresolved',localignr_taxonomy_picker_labels('42',idx)[[1]]$label),
            localignr_taxonomy_get_nodes('1',idx)$species_count == 2L,
            localignr_taxonomy_get_nodes('1',idx)$tip_count == 2L)
  rows <- data.frame(hit_ID=c('a','b','c'),taxon_id=c('9606','10090',NA))
  paths <- localignr_taxonomy_paths(rows$taxon_id,idx)
  summary <- localignr_taxonomy_rank_summary(rows,'class',paths,idx)
  stopifnot(sum(summary$count)==3L,summary$count[summary$group=='40674']==2L)
  message('PASS: persistent taxonomy, reuse, names, merged/deleted IDs, lineage, subtree counts and summaries.')
}
main()
