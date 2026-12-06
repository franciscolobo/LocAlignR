# Extracted from test-alignment_workspace.R:74

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "LocAlignR", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
.workspace_fixture <- function() {
  hsp <- function(score, e, id=8) sprintf(paste0('<Hsp><Hsp_bit-score>%s</Hsp_bit-score><Hsp_evalue>%s</Hsp_evalue>',
    '<Hsp_identity>%s</Hsp_identity><Hsp_align-len>10</Hsp_align-len><Hsp_query-from>1</Hsp_query-from><Hsp_query-to>10</Hsp_query-to>',
    '<Hsp_hit-from>1</Hsp_hit-from><Hsp_hit-to>10</Hsp_hit-to></Hsp>'),score,e,id)
  hit <- function(...) paste0('<Hit><Hit_id>duplicate</Hit_id><Hit_def>Test &amp; description</Hit_def><Hit_len>20</Hit_len><Hit_hsps>',paste0(...,collapse=''),'</Hit_hsps></Hit>')
  iter <- function(...) paste0('<Iteration><Iteration_query-def>query</Iteration_query-def><Iteration_query-len>20</Iteration_query-len><Iteration_hits>',paste0(...,collapse=''),'</Iteration_hits></Iteration>')
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastp</BlastOutput_program><BlastOutput_iterations>',
    iter(hit(hsp(20,'1e-5'),hsp(30,'1e-8')),hit(hsp(100,'1e-20'))),iter(hit(hsp(40,'1e-10'))),
    '</BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

# test -------------------------------------------------------------------------
idx <- localignr_alignment_index(.workspace_fixture())
df <- parse_blast_xml_to_df(.workspace_fixture())
meta <- data.frame(id=unique(df$hit_ID),taxon_name="Example",taxon_phylum="Example phylum",stringsAsFactors=FALSE)
prefs <- localignr_normalize_display(list(page_size=25L,bars=FALSE))
widget <- render_alignment_results_dt(df,meta,workspace=list(
    identity=localignr_workspace_identity(idx),span=localignr_workspace_span(idx),query_no=idx$keys$query_iteration,
    description=rep("Example",nrow(df)),selected=3L,preferences=prefs))
cols <- attr(widget$x,"colnames")
expect_true("taxon_phylum" %in% cols)
hidden <- unlist(lapply(Filter(function(x) identical(x$visible,FALSE),widget$x$options$columnDefs),function(x) x$targets))
expect_true(which(cols=="taxon_phylum") %in% hidden)
expect_false(which(cols=="taxon_name") %in% hidden)
