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

# Real TBLASTX convention: ascending XML bounds even on reverse translations.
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

test_that('translated frames control architecture, overview and pairwise orientation', {
  idx <- localignr_alignment_index(.orientation_fixture())
  m <- localignr_architecture_model(idx,1L)
  expect_equal(m$rows$q_from,rep(1,4))
  expect_equal(m$rows$q_to,rep(12,4))
  expect_equal(m$rows$q_start,c(12,12,1,1))
  expect_equal(m$rows$h_start,c(1,12,1,12))
  expect_equal(m$rows$q_direction,c(-1,-1,1,1))
  expect_equal(localignr_overview_rows(idx,1L,1:4)$direction,c(-1,-1,1,1))
  h <- localignr_alignment_hsp(idx,1L)
  expect_match(localignr_pairwise_text(h), 'Query\\s+12\\s+MAKT\\s+1')
  expect_match(localignr_pairwise_text(h), 'Sbjct\\s+1\\s+MAKT\\s+12')
  for (mode in c('ribbons','dotplot')) {
    svg <- localignr_architecture_view(m,mode,emphasis='all',export=TRUE)
    doc <- XML::xmlParse(svg,asText=TRUE,useInternalNodes=TRUE)
    groups <- XML::getNodeSet(doc,'//*[@data-xml-row]')
    expect_equal(as.integer(vapply(groups,XML::xmlGetAttr,character(1),name='data-xml-row')),c(2L,3L,4L,1L))
    for (g in groups) {
      row <- as.integer(XML::xmlGetAttr(g,'data-xml-row'))
      same <- row %in% c(2L,3L)
      if (mode=='ribbons') {
        poly <- XML::getNodeSet(g,'./*[local-name()="polygon"]')[[1L]]
        pts <- matrix(as.numeric(strsplit(XML::xmlGetAttr(poly,'points'),'[ ,]+')[[1L]]),ncol=2,byrow=TRUE)
        expect_equal(sign(pts[2,1]-pts[1,1])==sign(pts[3,1]-pts[4,1]),same)
      } else {
        l <- XML::getNodeSet(g,'./*[local-name()="line"]')[[1L]]
        xy <- as.numeric(vapply(c('x1','y1','x2','y2'),function(n) XML::xmlGetAttr(l,n),character(1)))
        # SVG y increases downward; the biological y axis increases upward.
        expect_equal(sign(xy[3]-xy[1])==sign(xy[2]-xy[4]),same)
        expect_equal(abs(xy[3]-xy[1]),abs(xy[4]-xy[2]),tolerance=1e-4)
      }
    }
  }
})

test_that('architecture emphasis retains selection and all report-scope records', {
  m <- localignr_architecture_model(localignr_alignment_index(.orientation_fixture()),2L)
  for (mode in c('ribbons','dotplot')) for (export in c(FALSE,TRUE)) {
    render <- function(emphasis, selected=2L) as.character(localignr_architecture_view(m,mode,selected=selected,export=export,emphasis=emphasis))
    highlighted <- render('highlight')
    # Exported SVG captions can wrap across separate text elements.
    svg_text <- gsub("<[^>]+>", " ", highlighted)
    svg_text <- gsub("[[:space:]]+", " ", svg_text)
    expect_match(svg_text,'Unselected HSPs are shown in faint gray.',fixed=TRUE)
    expect_match(highlighted,'stroke-opacity="0.35"',fixed=TRUE)
    only <- render('selected')
    expect_match(only,'data-xml-row="2"',fixed=TRUE)
    expect_false(grepl('data-xml-row="[134]"',only))
    all <- render('all',NA_integer_)
    for (i in 1:4) expect_match(all,sprintf('data-xml-row="%d"',i),fixed=TRUE)
    expect_false(grepl('lar-architecture-hsp lar-hsp-selected',all,fixed=TRUE))
  }
  expect_equal(localignr_normalize_display(list())$architecture_emphasis,'highlight')
  expect_equal(localignr_normalize_display(list(architecture_emphasis='selected'))$architecture_emphasis,'selected')
  expect_equal(localignr_normalize_display(list(architecture_emphasis='bad'))$architecture_emphasis,'highlight')
})

