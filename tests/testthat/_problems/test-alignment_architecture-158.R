# Extracted from test-alignment_architecture.R:158

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "LocAlignR", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
.architecture_fixture <- function(program='blastx') {
  hsp <- function(a,b,c,d) sprintf(paste0('<Hsp><Hsp_query-from>%s</Hsp_query-from><Hsp_query-to>%s</Hsp_query-to>',
    '<Hsp_hit-from>%s</Hsp_hit-from><Hsp_hit-to>%s</Hsp_hit-to><Hsp_identity>8</Hsp_identity><Hsp_align-len>10</Hsp_align-len>',
    '<Hsp_bit-score>120</Hsp_bit-score><Hsp_evalue>1e-10</Hsp_evalue></Hsp>'),a,b,c,d)
  hit <- function(...) paste0('<Hit><Hit_id>duplicate &amp; &lt;test&gt;</Hit_id><Hit_len>40</Hit_len><Hit_hsps>',paste0(...,collapse=''),'</Hit_hsps></Hit>')
  iter <- function(...) paste0('<Iteration><Iteration_query-def>query</Iteration_query-def><Iteration_query-len>120</Iteration_query-len><Iteration_hits>',paste0(...,collapse=''),'</Iteration_hits></Iteration>')
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>',program,'</BlastOutput_program><BlastOutput_iterations>',
    iter(hit(hsp(1,30,1,10),hsp(90,61,11,20),hsp(121,150,21,30)),hit(hsp(1,30,1,10))),iter(hit(hsp(1,30,1,10))),
    '</BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}
.orientation_fixture <- function(program='tblastx') {
  hs <- function(qf,hf) sprintf(paste0('<Hsp><Hsp_query-from>1</Hsp_query-from><Hsp_query-to>12</Hsp_query-to>',
    '<Hsp_hit-from>1</Hsp_hit-from><Hsp_hit-to>12</Hsp_hit-to><Hsp_query-frame>%d</Hsp_query-frame><Hsp_hit-frame>%d</Hsp_hit-frame>',
    '<Hsp_qseq>MAKT</Hsp_qseq><Hsp_hseq>MAKT</Hsp_hseq><Hsp_midline>MAKT</Hsp_midline>',
    '<Hsp_align-len>4</Hsp_align-len><Hsp_identity>4</Hsp_identity></Hsp>'),qf,hf)
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>',program,'</BlastOutput_program><BlastOutput_iterations>',
    '<Iteration><Iteration_query-def>Q</Iteration_query-def><Iteration_query-len>12</Iteration_query-len>',
    '<Iteration_hits><Hit><Hit_id>S</Hit_id><Hit_len>12</Hit_len><Hit_hsps>',
    hs(-1,1),hs(-1,-1),hs(1,1),hs(1,-1),'</Hit_hsps></Hit></Iteration_hits></Iteration></BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

# test -------------------------------------------------------------------------
m <- localignr_architecture_model(localignr_alignment_index(.orientation_fixture()),2L)
for (mode in c('ribbons','dotplot')) for (export in c(FALSE,TRUE)) {
    render <- function(emphasis, selected=2L) as.character(localignr_architecture_view(m,mode,selected=selected,export=export,emphasis=emphasis))
    highlighted <- render('highlight')
    svg_doc <- XML::xmlParse(
      highlighted,
      asText = TRUE,
      useInternalNodes = TRUE
    )
    svg_text <- paste(
      vapply(
      XML::getNodeSet(
        svg_doc,
        "//*[local-name()='text']"
      ),
      XML::xmlValue,
      character(1)
    ),
    collapse = " "
  )
  svg_text <- gsub("[[:space:]]+", " ", svg_text)
  expect_match(
    svg_text,
    "Unselected HSPs are shown in faint gray.",
    fixed = TRUE
  )
    expect_match(highlighted,'stroke-opacity="0.35"',fixed=TRUE)
    only <- render('selected')
    expect_match(only,'data-xml-row="2"',fixed=TRUE)
    expect_false(grepl('data-xml-row="[134]"',only))
    all <- render('all',NA_integer_)
    for (i in 1:4) expect_match(all,sprintf('data-xml-row="%d"',i),fixed=TRUE)
    expect_false(grepl('lar-architecture-hsp lar-hsp-selected',all,fixed=TRUE))
  }
