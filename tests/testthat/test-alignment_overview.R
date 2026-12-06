# Fixtures deliberately repeat query descriptions and subject accessions.
.overview_fixture <- function() {
  tag <- function(k,v) paste0('<',k,'>',v,'</',k,'>')
  hsp <- function(a,b,score,identity=8,len=10,eval='1e-9') paste0('<Hsp>',
    tag('Hsp_query-from',a),tag('Hsp_query-to',b),tag('Hsp_hit-from',1),tag('Hsp_hit-to',10),
    tag('Hsp_identity',identity),tag('Hsp_align-len',len),tag('Hsp_bit-score',score),tag('Hsp_evalue',eval),'</Hsp>')
  hit <- function(...) paste0('<Hit><Hit_id>same &amp; hit</Hit_id><Hit_len>200</Hit_len><Hit_hsps>',paste0(...,collapse=''),'</Hit_hsps></Hit>')
  iter <- function(...) paste0('<Iteration><Iteration_query-def>same query</Iteration_query-def><Iteration_query-len>100</Iteration_query-len><Iteration_hits>',paste0(...,collapse=''),'</Iteration_hits></Iteration>')
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastn</BlastOutput_program><BlastOutput_iterations>',
    iter(hit(hsp(1,10,20),hsp(15,6,30)),hit(hsp(10,19,100))),iter(hit(hsp(1,10,40))),
    '</BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

test_that('overview preserves document-local query and hit identity and original row filters', {
  idx <- localignr_alignment_index(.overview_fixture())
  q <- localignr_overview_queries(idx)
  expect_equal(q$query_iteration,1:2)
  expect_equal(q$length,c(100,100))
  d <- localignr_overview_rows(idx,1,c(3,2,4,2,99,NA,0))
  expect_equal(d$xml_row,c(3L,2L))
  expect_equal(d$hit_index,c(2L,1L))
  expect_equal(d$start,c(10,6))
  expect_equal(d$end,c(19,15))
  expect_equal(d$direction,c(1L,-1L))
  expect_equal(d$identity,c(80,80))
  expect_equal(nrow(localignr_overview_rows(idx,1,integer())),0L)
  expect_equal(nrow(localignr_overview_rows(idx,1,NULL)),0L)
  expect_equal(localignr_overview_rows(idx,2,1:4)$xml_row,4L)
})

test_that('coverage uses inclusive interval unions per hit without allocating query-length vectors', {
  idx <- localignr_alignment_index(.overview_fixture())
  d <- localignr_overview_rows(idx,1,1:4)
  m <- localignr_overview_prepare(d,100)
  expect_equal(m$hits,c(2L,1L))
  expect_equal(m$coverage$start,c(1,10,16,20))
  expect_equal(m$coverage$end,c(9,15,19,100))
  expect_equal(m$coverage$count,c(1,2,1,0))
  expect_equal(localignr_overview_union(c(1,3,6),c(2,5,7)),data.frame(start=1,end=7))
  expect_equal(nrow(localignr_overview_coverage(d,1e10)),4L)
  expect_equal(localignr_overview_prepare(d,100,'coverage',1)$hits,1L)
  expect_equal(localignr_overview_prepare(d,100,'bitscore',1)$hits,2L)
  expect_equal(nrow(localignr_overview_prepare(d,100,max_hsps=2)$rows),1L)
  expect_equal(localignr_overview_lanes(c(1,6,11),c(10,15,20)),c(1L,2L,1L))
})

test_that('invalid coordinates and missing metrics are handled explicitly', {
  d <- localignr_overview_rows(localignr_alignment_index(.overview_fixture()),1,1:3)
  d$end[1] <- 101; d$identity[2] <- NA_real_; d$evalue[2] <- 0
  m <- localignr_overview_prepare(d,100)
  expect_equal(m$invalid_hsps,1L)
  expect_equal(m$total_hsps,2L)
  expect_equal(localignr_overview_colors(d,'identity')$colors[2],'#a1a1aa')
  expect_equal(localignr_overview_colors(d,'evalue')$colors[2],'#172554')
  expect_equal(localignr_overview_colors(d,'taxonomy')$colors,rep('#a1a1aa',3))
  empty <- localignr_overview_prepare(d[FALSE,],100)
  expect_equal(empty$coverage$count,0)
  expect_match(as.character(localignr_overview_view(empty)), 'No valid HSPs')
})

test_that('SVG renders all displayed HSPs, escapes labels and supplies a coverage legend', {
  d <- localignr_overview_rows(localignr_alignment_index(.overview_fixture()),1,1:3)
  d$subject[1:2] <- '<script>bad</script>'
  d$taxon <- c('Firmicutes','Firmicutes','Proteobacteria')
  m <- localignr_overview_prepare(d,100)
  for (scheme in c('identity','bitscore','evalue','taxonomy')) {
    html <- as.character(localignr_overview_view(m,scheme,'nt'))
    expect_match(html,'<svg',fixed=TRUE)
    expect_match(html,'&lt;script&gt;bad&lt;/script&gt;',fixed=TRUE)
    expect_false(grepl('<script>',html,fixed=TRUE))
    expect_equal(length(regmatches(html,gregexpr('<polygon ',html,fixed=TRUE))[[1]]),3L)
    expect_match(html,'Displayed-hit coverage',fixed=TRUE)
    expect_match(html,'Query direction reverse',fixed=TRUE)
  }
})


test_that('overview defaults to XML rows independently of DT synchronization', {
  idx <- localignr_alignment_index(.overview_fixture())
  expect_equal(localignr_overview_scope_rows(idx), 1:4)
  expect_equal(localignr_overview_scope_rows(idx, FALSE, integer()), 1:4)
  expect_equal(localignr_overview_scope_rows(idx, TRUE, NULL), integer())
  expect_equal(localignr_overview_scope_rows(idx, TRUE, integer()), integer())
  expect_equal(localignr_overview_scope_rows(idx, TRUE, c(3L, 2L)), c(3L, 2L))
  d <- localignr_overview_rows(idx, 1, localignr_overview_scope_rows(idx))
  expect_equal(d$xml_row, 1:3)
  expect_match(as.character(localignr_overview_view(localignr_overview_prepare(d, 100))), '<svg', fixed=TRUE)
})

test_that('zoom clips HSPs without changing XML ordinals or coverage model', {
  d <- localignr_overview_rows(localignr_alignment_index(.overview_fixture()),1,1:3)
  m <- localignr_overview_prepare(d,100)
  html <- as.character(localignr_overview_view(m,interactive=TRUE,window=c(16,19)))
  expect_match(html,'data-xml-row="3"',fixed=TRUE)
  expect_false(grepl('data-xml-row="1"',html,fixed=TRUE))
  expect_false(grepl('data-xml-row="2"',html,fixed=TRUE))
  expect_equal(m$coverage$count,c(1,2,1,0))
})

test_that('overview export retains focus, selected row and visible color legend', {
  idx <- localignr_alignment_index(.overview_fixture())
  m <- localignr_overview_prepare(localignr_overview_rows(idx,1,1:3),100)
  svg <- localignr_overview_view(m,'identity','nt',selected_row=2L,interactive=TRUE,
    window=c(6,15),export=TRUE,export_title='Query & test')
  expect_equal(XML::xmlName(XML::xmlRoot(XML::xmlParse(svg,asText=TRUE))),'svg')
  expect_match(svg,'Query window: 6–15 of 100 nt',fixed=TRUE)
  expect_match(svg,'Query &amp; test',fixed=TRUE)
  expect_match(svg,'lar-hsp-selected',fixed=TRUE)
  expect_match(svg,'75–&lt;100%',fixed=TRUE)
  expect_match(svg,'Displayed-hit coverage',fixed=TRUE)
  m$rows <- m$rows[FALSE,]
  expect_null(localignr_overview_view(m,export=TRUE))
})
