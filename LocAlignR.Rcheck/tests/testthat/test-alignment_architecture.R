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
test_that('architecture groups by XML hit and preserves native endpoints', {
  idx <- localignr_alignment_index(.architecture_fixture())
  m <- localignr_architecture_model(idx,2L)
  expect_equal(m$rows$xml_row,1:2)
  expect_equal(m$selected,2L)
  expect_equal(m$total,3L)
  expect_equal(m$omitted,1L)
  expect_equal(m$units,c('nt','aa'))
  expect_equal(m$query_length,120)
  expect_equal(m$subject_length,40)
  expect_equal(m$rows$q_direction,c(1,-1))
  expect_equal(m$rows$h_direction,c(1,1))
  expect_equal(m$rows$identity,c(80,80))
  expect_equal(localignr_architecture_model(idx,4L)$rows$xml_row,4L)
  expect_equal(localignr_architecture_model(idx,5L)$rows$xml_row,5L)
  expect_equal(localignr_architecture_model(localignr_alignment_index(.architecture_fixture('tblastn')),1L)$units,c('aa','nt'))
  expect_equal(localignr_architecture_model(localignr_alignment_index(.architecture_fixture('tblastx')),1L)$units,c('nt','nt'))
})
test_that('inclusive span boundaries preserve reversed and single-position HSPs', {
  expect_equal(localignr_architecture_edges(1,30,1),c(0,30))
  expect_equal(localignr_architecture_edges(90,61,-1),c(90,60))
  expect_equal(localignr_architecture_edges(5,5,1),c(4,5))
  expect_equal(localignr_architecture_edges(5,5,-1),c(5,4))
})
test_that('architecture SVG modes expose valid clickable XML rows and escape labels', {
  m <- localignr_architecture_model(localignr_alignment_index(.architecture_fixture()),2L)
  for(mode in c('ribbons','dotplot')) {
    html <- as.character(localignr_architecture_view(m,mode,'identity'))
    expect_match(html,'data-xml-row="1"',fixed=TRUE)
    expect_match(html,'class="lar-architecture-hsp lar-hsp-selected" data-xml-row="2"',fixed=TRUE)
    expect_false(grepl('data-xml-row="3"',html,fixed=TRUE))
    expect_match(html,'Relative orientation: opposite',fixed=TRUE)
    expect_false(grepl('<test>',html,fixed=TRUE))
    expect_match(html,'tabindex="0" role="button"',fixed=TRUE)
  }
  expect_match(as.character(localignr_architecture_view(m)),'independent native-coordinate scales',fixed=TRUE)
  m$rows <- m$rows[FALSE,]
  expect_match(as.character(localignr_architecture_view(m)),'No HSPs',fixed=TRUE)
})
test_that('architecture preferences normalize and remain backward compatible', {
  p <- localignr_normalize_display(list(architecture_mode='dotplot',architecture_color='hsp',inspector='architecture'))
  expect_equal(p$architecture_mode,'dotplot')
  expect_equal(p$architecture_color,'hsp')
  expect_equal(p$inspector,'architecture')
  expect_equal(localignr_normalize_display(list(architecture_mode='unknown')),localignr_display_defaults())
  expect_equal(localignr_normalize_display(p),p)
})

test_that('architecture windows retain original HSP identities', {
  m <- localignr_architecture_model(localignr_alignment_index(.architecture_fixture()),2L)
  for(mode in c('ribbons','dotplot')) {
    html <- as.character(localignr_architecture_view(m,mode,query_window=c(60,95),subject_window=c(11,20)))
    expect_match(html,'data-xml-row="2"',fixed=TRUE)
    expect_false(grepl('data-xml-row="1"',html,fixed=TRUE))
    expect_match(html,'clip-path=',fixed=TRUE)
  }
})

test_that('architecture exports both views with native windows, identifiers and legends', {
  m <- localignr_architecture_model(localignr_alignment_index(.architecture_fixture()),2L)
  for(mode in c('ribbons','dotplot')) {
    svg <- localignr_architecture_view(m,mode,'bitscore',query_window=c(60,95),subject_window=c(11,20),export=TRUE)
    expect_equal(XML::xmlName(XML::xmlRoot(XML::xmlParse(svg,asText=TRUE))),'svg')
    expect_match(svg,'60–95 of 120 nt',fixed=TRUE)
    expect_match(svg,'11–20 of 40 aa',fixed=TRUE)
    expect_match(svg,'data-xml-row="2"',fixed=TRUE)
    expect_false(grepl('data-xml-row="1"',svg,fixed=TRUE))
    expect_match(svg,'200–&lt;500',fixed=TRUE)
    expect_match(svg,'clip-path=',fixed=TRUE)
  }
  m$rows <- m$rows[FALSE,]
  expect_null(localignr_architecture_view(m,export=TRUE))
})
