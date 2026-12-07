.report_fixture <- function() {
  h <- paste0('<Hsp><Hsp_bit-score>25.1234</Hsp_bit-score><Hsp_evalue>1.234567e-10</Hsp_evalue>',
    '<Hsp_query-from>1</Hsp_query-from><Hsp_query-to>4</Hsp_query-to><Hsp_hit-from>2</Hsp_hit-from><Hsp_hit-to>5</Hsp_hit-to>',
    '<Hsp_identity>4</Hsp_identity><Hsp_positive>4</Hsp_positive><Hsp_gaps>0</Hsp_gaps><Hsp_align-len>4</Hsp_align-len>',
    '<Hsp_qseq>MAKT</Hsp_qseq><Hsp_hseq>MAKT</Hsp_hseq><Hsp_midline>MAKT</Hsp_midline></Hsp>')
  hit <- function(n) paste0('<Hit><Hit_id>same</Hit_id><Hit_len>10</Hit_len><Hit_hsps>',paste(rep(h,n),collapse=''),'</Hit_hsps></Hit>')
  q <- function(hits) paste0('<Iteration><Iteration_query-def>same &lt;script&gt;alert(1)&lt;/script&gt;</Iteration_query-def><Iteration_query-len>10</Iteration_query-len><Iteration_hits>',hits,'</Iteration_hits></Iteration>')
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastp</BlastOutput_program><BlastOutput_version>test</BlastOutput_version><BlastOutput_db>example</BlastOutput_db><BlastOutput_iterations>',q(paste0(hit(2),hit(1))),q(hit(1)),q(''),'</BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

test_that('report scopes use XML ordinals rather than duplicated accessions', {
  idx <- localignr_alignment_index(.report_fixture())
  expect_equal(localignr_report_rows(idx,'hsp',2L),2L)
  expect_equal(localignr_report_rows(idx,'hit',2L),1:2)
  expect_equal(localignr_report_rows(idx,'query',2L),1:3)
  expect_equal(localignr_report_rows(idx,'query',4L),4L)
  expect_equal(localignr_report_rows(idx,'all'),1:4)
  expect_equal(localignr_report_rows(idx,'filtered',filtered=c(4L,2L,2L)),c(2L,4L))
  expect_length(localignr_report_rows(idx,'filtered',filtered=integer()),0)
  expect_error(localignr_report_rows(idx,'filtered'),'not synchronized')
  expect_error(localignr_report_rows(idx,'filtered',filtered=5L),'Invalid')
  expect_error(localignr_report_rows(idx,'hit'),'Select an HSP')
})

test_that('offline report embeds scoped graphics, escaped metadata and precise scores', {
  doc <- .report_fixture(); idx <- localignr_alignment_index(doc); df <- parse_blast_xml_to_df(doc)
  file <- tempfile(fileext='.html'); on.exit(unlink(file))
  meta <- data.frame(id='same',taxon_phylum='Example phylum')
  localignr_write_enhanced_report(file,doc,df,meta,idx,scope='filtered',filtered=c(2L,4L), max_queries=1L,max_hits=1L,max_pairwise=1L)
  text <- paste(readLines(file,warn=FALSE),collapse='\n')
  # Inspect the serialized file, not the tag object: head extraction previously
  # removed the stylesheet and metadata from the standalone report.
  html <- suppressWarnings(XML::htmlParse(file, useInternalNodes=TRUE))
  expect_length(XML::getNodeSet(html, '/html/head/style'), 1L)
  expect_length(XML::getNodeSet(html, '/html/head/meta[@charset="UTF-8"]'), 1L)
  expect_match(XML::xmlValue(XML::getNodeSet(html, '/html/head/style')[[1L]]), '.report-header', fixed=TRUE)
  expect_length(XML::getNodeSet(html, '/html/body/header[@class="report-header"]'), 1L)
  expect_length(XML::getNodeSet(html, '/html/body/script'), 1L)
  expect_match(text,'2 queries with hits · 2 hits · 2 HSPs',fixed=TRUE)
  expect_match(text,'1 of 2 queries illustrated',fixed=TRUE)
  expect_match(text,'1 of 2 hits illustrated',fixed=TRUE)
  expect_match(text,'1 of 2 HSPs illustrated',fixed=TRUE)
  expect_match(text,'1.234567e-10',fixed=TRUE)
  expect_match(text,'Example phylum',fixed=TRUE)
  expect_match(text,'&lt;script&gt;alert(1)&lt;/script&gt;',fixed=TRUE)
  expect_false(grepl('<script>alert(1)</script>',text,fixed=TRUE))
  expect_false(grepl('<script src=',text,fixed=TRUE))
  expect_match(text,'id="r2-lar-ribbon-window"',fixed=TRUE)
  expect_match(text,'url(#d2-lar-dot-window)',fixed=TRUE)
  expect_false(grepl('data-xml-row="1"',text,fixed=TRUE))
  expect_error(localignr_write_enhanced_report(file,doc,df,meta,idx,scope='filtered',filtered=integer()),'No HSPs')
})

test_that('report progress reflects actual scoped illustration limits', {
  doc <- .report_fixture(); idx <- localignr_alignment_index(doc)
  df <- parse_blast_xml_to_df(doc)
  file <- tempfile(fileext='.html'); on.exit(unlink(file))
  events <- list()
  localignr_write_enhanced_report(file,doc,df,empty_subject_meta(),idx,scope='all',
    sections=c('table','overview','architecture','pairwise'),max_queries=1L,max_hits=1L,max_pairwise=2L,
    progress=function(stage,completed,total,detail) {
      events[[length(events)+1L]] <<- list(stage=stage,completed=completed,total=total)
    })
  final_count <- function(stage) {
    x <- Filter(function(e) identical(e$stage,stage),events)
    x[[length(x)]]$completed
  }
  expect_equal(final_count('Building results table'),4L)
  expect_equal(final_count('Rendering HSP overviews'),1L)
  expect_equal(final_count('Rendering alignment architecture'),1L)
  expect_equal(final_count('Rendering pairwise alignments'),2L)
  expect_identical(tail(events,1)[[1L]]$stage,'Writing standalone HTML document')
  expect_true(file.exists(file))
})
