pairwise_fixture <- function(program='blastx') list(program=program,qseq='MA-K',mid='M+ K',hseq='MSLK',q_from=90,q_to=82,h_from=1,h_to=4,identity=2,positives=3,gaps=1,alignment_length=4)

test_that('pairwise viewer preserves translated coordinates and class colors', {
  h <- pairwise_fixture()
  html <- as.character(localignr_pairwise_view(h))
  expect_match(html,'90..88',fixed=TRUE)
  expect_match(html,'84..82',fixed=TRUE)
  expect_match(html,'positive',fixed=TRUE)
  expect_match(html,'#FFE4A8',fixed=TRUE)
  expect_match(html,'2/4 (50.0%)',fixed=TRUE)
  expect_match(html,'Column 3',fixed=TRUE)
  expect_match(localignr_pairwise_text(h),'90',fixed=TRUE)
})

test_that('protein schemes are not offered for nucleotide or unknown programs', {
  expect_false('clustal' %in% localignr_pairwise_schemes('blastn'))
  expect_false('properties' %in% localignr_pairwise_schemes(NA_character_))
  expect_true('clustal' %in% localignr_pairwise_schemes('tblastx'))
  expect_equal(localignr_pairwise_palette('properties',c('A','D','-'),rep('identity',3)),c('#D7E8FA','#F7CACA','#E5E7EB'))
})

test_that('missing or inconsistent metadata does not invent coordinates or positives', {
  h <- pairwise_fixture(); h$mid <- NA_character_; h$q_to <- 81
  html <- as.character(localignr_pairwise_view(h))
  expect_match(html,'Query coordinates unavailable',fixed=TRUE)
  expect_match(html,'Midline missing',fixed=TRUE)
  expect_match(html,'unavailable',fixed=TRUE)
  h$qseq <- NA_character_
  expect_match(as.character(localignr_pairwise_view(h)),'Alignment sequence is missing',fixed=TRUE)
})

test_that('plain mode is escaped and selectable', {
  h <- pairwise_fixture('blastp'); h$qseq <- '<A-K'; h$q_from <- 1; h$q_to <- 3
  html <- as.character(localignr_pairwise_view(h,'plain'))
  expect_match(html,'&lt;A-K',fixed=TRUE)
  expect_false(grepl('<A-K',html,fixed=TRUE))
})

test_that('HSP navigation stays within document-local query and hit', {
  idx <- list(keys=data.frame(query_iteration=c(1,1,1,2),hit_index=c(1,1,2,1),hsp_index=c(1,2,1,1)))
  expect_equal(localignr_pairwise_siblings(idx,2),1:2)
  expect_equal(localignr_pairwise_siblings(idx,4),4L)
})


test_that('colored alignment blocks contain three horizontal rows without tag whitespace', {
  h <- pairwise_fixture()
  for (scheme in c('match','properties','clustal')) {
    html <- as.character(localignr_pairwise_view(h, scheme))
    block <- sub('(?s)^.*?<pre[^>]*>(.*?)</pre>.*$', '\\1', html, perl=TRUE)
    text <- gsub('<[^>]*>', '', block)
    rows <- strsplit(trimws(text), '\n', fixed=TRUE)[[1L]]
    expect_length(rows, 3L)
    expect_match(rows[1L], '^Query +90  MA-K +82$')
    expect_match(rows[3L], '^ *Sbjct +1  MSLK +4$')
    expect_match(block, '</span><span', fixed=TRUE)
  }
})

test_that('midline-supported masked protein identities are neutral and preserve X', {
  h <- list(program='tblastx', qseq='AXX-X*', mid='AK+ R*', hseq='AKTGR*',
    q_from=1, q_to=15, h_from=18, h_to=1, identity=4, positives=5,
    gaps=1, alignment_length=6)
  m <- localignr_alignment_columns(h$qseq,h$mid,h$hseq,1,15,18,1,'tblastx')
  expect_equal(m$columns$match_class,c('identity','masked identity','positive','gap','masked identity','identity'))
  for (scheme in c('match','properties','clustal')) {
    html <- as.character(localignr_pairwise_view(h,scheme))
    expect_match(html,'#D5DEE9',fixed=TRUE)
    expect_match(html,'X preserved as reported',fixed=TRUE)
    expect_match(html,'4/6 (66.7%)',fixed=TRUE)
    expect_equal(m$columns$query, strsplit(h$qseq,'')[[1L]])
  }
  for (program in c('blastn','tblastx')) {
    mid <- if(program=='blastn') 'K' else NA_character_
    m <- localignr_alignment_columns('X',mid,'K',1,1,1,1,program)
    expect_equal(m$columns$match_class,'mismatch')
  }
})
