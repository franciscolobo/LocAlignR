# Synthetic BLAST+ outfmt 5 batches, including restarted ordinals and IDs.
xml_reader_iteration <- function(n, label, hit = TRUE) {
  paste0('<Iteration><Iteration_iter-num>', n, '</Iteration_iter-num>',
         '<Iteration_query-ID>Query_', n, '</Iteration_query-ID>',
         '<Iteration_query-def>', label, '</Iteration_query-def>',
         '<Iteration_query-len>3</Iteration_query-len><Iteration_hits>',
         if (hit) paste0('<Hit><Hit_id>subject</Hit_id><Hit_len>3</Hit_len>',
           '<Hit_hsps><Hsp><Hsp_bit-score>20</Hsp_bit-score><Hsp_evalue>0.01</Hsp_evalue>',
           '<Hsp_query-from>1</Hsp_query-from><Hsp_query-to>3</Hsp_query-to>',
           '<Hsp_hit-from>1</Hsp_hit-from><Hsp_hit-to>3</Hsp_hit-to>',
           '<Hsp_qseq>ABC</Hsp_qseq><Hsp_hseq>ADC</Hsp_hseq>',
           '<Hsp_midline>A C</Hsp_midline></Hsp></Hit_hsps></Hit>') else '',
         '</Iteration_hits><Iteration_stat><Statistics><Statistics_db-num>10</Statistics_db-num>',
         '</Statistics></Iteration_stat></Iteration>')
}
xml_reader_batch <- function(..., db = 'swissprot', first = 'first') {
  c('<?xml version="1.0"?>',
    '<!DOCTYPE BlastOutput PUBLIC "-//NCBI//NCBI BlastOutput/EN" "http://www.ncbi.nlm.nih.gov/dtd/NCBI_BlastOutput.dtd">',
    '<BlastOutput>', '<BlastOutput_program>blastp</BlastOutput_program>',
    '<BlastOutput_version>BLASTP 2.16.0+</BlastOutput_version>',
    paste0('<BlastOutput_db>', db, '</BlastOutput_db>'),
    '<BlastOutput_query-ID>Query_1</BlastOutput_query-ID>',
    paste0('<BlastOutput_query-def>', first, '</BlastOutput_query-def>'),
    '<BlastOutput_query-len>3</BlastOutput_query-len>',
    '<BlastOutput_param><Parameters><Parameters_expect>1e-05</Parameters_expect></Parameters></BlastOutput_param>',
    '<BlastOutput_iterations>', ..., '</BlastOutput_iterations>', '</BlastOutput>', '')
}
xml_reader_file <- function(lines) {
  f <- tempfile(fileext = '.xml')
  writeLines(lines, f, useBytes = TRUE)
  f
}
xml_reader_values <- function(doc, path) {
  vapply(XML::getNodeSet(doc, path), XML::xmlValue, character(1))
}

test_that('ordinary XML retains its original iteration numbers and values', {
  f <- xml_reader_file(xml_reader_batch(xml_reader_iteration(7, 'ordinary')))
  on.exit(unlink(f))
  doc <- localignr_read_alignment_xml(f)
  expect_true(inherits(doc, 'XMLInternalDocument'))
  expect_identical(xml_reader_values(doc, '//Iteration_iter-num'), '7')
  expect_identical(xml_reader_values(doc, '//Hsp_midline'), 'A C')
})

test_that('concatenated BLAST batches preserve queries, HSPs and statistics', {
  a <- xml_reader_batch(xml_reader_iteration(1, 'same &amp; name'),
                        xml_reader_iteration(2, 'no hit', FALSE))
  b <- xml_reader_batch(xml_reader_iteration(1, 'same &amp; name'), first = 'different header')
  f <- xml_reader_file(c(a, b))
  on.exit(unlink(f))
  original <- readLines(f)
  doc <- localignr_read_alignment_xml(f)
  expect_identical(xml_reader_values(doc, '//Iteration_iter-num'), as.character(1:3))
  expect_identical(xml_reader_values(doc, '//Iteration_query-ID'), c('Query_1','Query_2','Query_1'))
  expect_identical(xml_reader_values(doc, '//Iteration_query-def'), c('same & name','no hit','same & name'))
  expect_identical(xml_reader_values(doc, '//Statistics_db-num'), rep('10', 3))
  expect_identical(xml_reader_values(doc, '//Hsp_midline'), rep('A C', 2))
  expect_identical(xml_reader_values(doc, '//Hsp_evalue'), rep('0.01', 2))
  expect_identical(localignr_alignment_index(doc)$keys$query_iteration, c(1L,3L))
  expect_equal(nrow(parse_blast_xml_to_df(doc)), 2L)
  expect_identical(readLines(f), original)
})

test_that('incompatible headers and truncated batches fail closed', {
  a <- xml_reader_batch(xml_reader_iteration(1, 'first'))
  b <- xml_reader_batch(xml_reader_iteration(1, 'second'), db = 'other')
  f <- xml_reader_file(c(a, b))
  on.exit(unlink(f))
  expect_error(localignr_read_alignment_xml(f), 'Incompatible BLAST XML headers', class = 'localignr_xml_error')
  writeLines(c(a, b[seq_len(length(b)-2L)]), f)
  expect_error(localignr_read_alignment_xml(f), 'batch 2', class = 'localignr_xml_error')
  writeLines(c(a, 'garbage'), f)
  expect_error(localignr_read_alignment_xml(f), 'Invalid alignment XML', class = 'localignr_xml_error')
  writeLines('<Other/>', f)
  expect_error(localignr_read_alignment_xml(f), 'Expected BLAST/DIAMOND', class = 'localignr_xml_error')
})

test_that('40 batches retain all 979 iterations in file order', {
  sizes <- c(rep(25L, 39L), 4L)
  offset <- 0L
  batches <- lapply(sizes, function(n) {
    it <- vapply(seq_len(n), function(i) xml_reader_iteration(i, paste0('query-', offset + i), FALSE), character(1))
    offset <<- offset + n
    do.call(xml_reader_batch, as.list(it))
  })
  f <- xml_reader_file(unlist(batches, use.names = FALSE))
  on.exit(unlink(f))
  doc <- localignr_read_alignment_xml(f)
  expect_identical(xml_reader_values(doc, '//Iteration_iter-num'), as.character(seq_len(979L)))
  expect_identical(xml_reader_values(doc, '//Iteration_query-def'), paste0('query-', seq_len(979L)))
  expect_equal(nrow(parse_blast_xml_to_df(doc)), 0L)
})

test_that('XML batch progress counts completed batches', {
  f <- xml_reader_file(c(xml_reader_batch(xml_reader_iteration(1,'first')),xml_reader_batch(xml_reader_iteration(1,'second'))))
  on.exit(unlink(f))
  seen <- integer()
  doc <- localignr_read_alignment_xml(f,progress=function(stage,completed,total,detail) {
    if (identical(stage,'Normalizing BLAST XML batches')) {
      expect_equal(total,2L)
      seen <<- c(seen,completed)
    }
  })
  expect_equal(seen,0:2)
  expect_length(XML::getNodeSet(doc,'//Iteration'),2L)
})
