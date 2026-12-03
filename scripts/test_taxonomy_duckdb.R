#!/usr/bin/env Rscript
# Exercise real persistent backend without network, registry, or native engines.
for (f in c('13_taxonomy.R','14_taxonomy_build.R','19_taxonomy_duckdb.R','20_taxonomy_composition.R','21_taxonomy_picker.R','16_taxonomy_annotation.R','17_taxonomy_summary.R'))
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
  map <- file.path(d,'sequence_taxid.tsv')
  writeLines(c('id\ttaxid','a\t9606','b\t123','c\t10090','d\t40674'),map)
  localignr_taxonomy_db_close(idx)
  dest <- localignr_composition_build(map,d,5)
  stamp2 <- file.info(dest)$mtime
  stopifnot(identical(dest,localignr_composition_build(map,d,5)), identical(stamp2,file.info(dest)$mtime))
  comp <- localignr_composition_connect(map,d,verify_map=TRUE)
  on.exit(localignr_taxonomy_db_close(comp),add=TRUE,after=FALSE)
  z <- localignr_composition_get(comp,c('1','40674','9606','123'))
  root <- z[z$taxid=='1',]; human <- z[z$taxid=='9606',]; strain <- z[z$taxid=='123',]
  stopifnot(root$subtree_sequence_count==4,root$observed_taxid_count==4,
            root$observed_species_count==2,root$observed_tip_count==2,
            human$direct_sequence_count==1,human$subtree_sequence_count==2,
            strain$observed_species_count==0,comp$metadata$unresolved_sequences==1,
            comp$metadata$coverage_percent==80)
  localignr_taxonomy_db_close(comp)
  # Exercise the same choice-building and preview functions used by Shiny.
  idx <- localignr_taxonomy_db_connect(d)
  picker <- localignr_picker_load(list(taxonomy_map_path=map,taxonomy_dir=d),idx)
  nodes <- picker$nodes; choices <- picker$choices
    stopifnot(nrow(choices)==4L, !"1" %in% choices$value, !anyDuplicated(choices$value),
    grepl('human', choices$aliases[choices$value=='9606'], fixed=TRUE),
    grepl('2 seqs', choices$label[choices$value=='9606'], fixed=TRUE))
  resolved <- localignr_picker_resolve(c('40674','9606','123','998'),nodes,idx)
  stopifnot(all(resolved$represented), resolved$canonical[4]=='9606')
  inc <- localignr_picker_filter_preview(nodes,picker$metadata,resolved,'include')
  exc <- localignr_picker_filter_preview(nodes,picker$metadata,resolved,'exclude')
  stopifnot(inc$retained_mapped==4,inc$overlapping_taxa==2,identical(inc$effective_taxids,'40674'),
    exc$retained_mapped==0,exc$unresolved==1,exc$total==5)
  disjoint <- localignr_picker_resolve(c('9606','10090'),nodes,idx)
  stopifnot(localignr_picker_filter_preview(nodes,picker$metadata,disjoint,'include')$retained_mapped==3,
    localignr_picker_filter_preview(nodes,picker$metadata,disjoint,'exclude')$retained_mapped==1)
  bad <- localignr_picker_resolve(c('9606','42','998'),nodes,idx)
  augmented <- localignr_picker_selected_choices(choices,bad)
  stopifnot(identical(bad$represented,c(TRUE,FALSE,TRUE)),nrow(augmented)==6L,
    grepl('not represented',augmented$label[augmented$value=='42'],fixed=TRUE),
    grepl('saved TaxID 998',augmented$label[augmented$value=='998'],fixed=TRUE),
    inherits(try(localignr_picker_filter_preview(nodes,picker$metadata,bad,'include'),silent=TRUE),'try-error'))
  # A valid current reference taxon can still be absent in a particular DB.
  absent <- localignr_picker_resolve('10090',nodes[nodes$taxid!='10090',],idx)
  stopifnot(identical(absent$canonical,'10090'), !absent$represented,
    nrow(localignr_picker_selected_choices(localignr_picker_empty_choices(),absent))==1L,
    localignr_picker_filter_preview(nodes,picker$metadata,
      localignr_picker_resolve(c('1','9606'),nodes,idx),'include')$retained_mapped==4)
  localignr_taxonomy_db_close(idx)
  message('PASS: database-specific choices, aliases, saved IDs and overlap-aware filter preview.')
  localignr_taxonomy_db_close(comp)
  writeLines(c('id\ttaxid','changed\t9606'),map)
  stopifnot(inherits(try(localignr_composition_build(map,d,5),silent=TRUE),'try-error'))
  message('PASS: observed composition counts, partial coverage, reuse and stale-map detection.')
  message('PASS: persistent taxonomy, reuse, names, merged/deleted IDs, lineage, subtree counts and summaries.')
}
main()
