# Synthetic BLAST XML v1 fixtures; no native engines or databases required.
.alignment_fixture <- function(program, q_from, q_to, h_from, h_to,
                               q = "MA-K", h = "MALK", mid = "MA K") {
  tag <- function(n, v) paste0("<", n, ">", v, "</", n, ">")
  hsp <- paste0("<Hsp>", tag("Hsp_query-from", q_from), tag("Hsp_query-to", q_to),
                tag("Hsp_hit-from", h_from), tag("Hsp_hit-to", h_to),
                tag("Hsp_qseq", q), tag("Hsp_hseq", h),
                if (!is.null(mid)) tag("Hsp_midline", mid),
                tag("Hsp_bit-score", 77), tag("Hsp_evalue", "1e-15"),
                tag("Hsp_identity", 3), tag("Hsp_align-len", nchar(q)), "</Hsp>")
  XML::xmlParse(paste0("<BlastOutput>", if (!is.null(program)) tag("BlastOutput_program", program),
    "<BlastOutput_iterations><Iteration><Iteration_query-def>Q</Iteration_query-def>",
    "<Iteration_query-len>100</Iteration_query-len><Iteration_hits><Hit><Hit_id>H</Hit_id>",
    "<Hit_len>200</Hit_len><Hit_hsps>", hsp,
    "</Hit_hsps></Hit></Iteration_hits></Iteration></BlastOutput_iterations></BlastOutput>"),
    asText = TRUE, useInternalNodes = TRUE)
}

test_that("all supported coordinate modes preserve inclusive endpoints", {
  modes <- list(blastn = c(1, 1), blastp = c(1, 1), blastx = c(3, 1),
                tblastn = c(1, 3), tblastx = c(3, 3))
  for (program in names(modes)) {
    step <- modes[[program]]
    for (qd in c(-1, 1)) for (hd in c(-1, 1)) {
      qt <- 50 + qd * (3 * step[1] - 1)
      ht <- 100 + hd * (4 * step[2] - 1)
      doc <- .alignment_fixture(program, 50, qt, 100, ht)
      idx <- localignr_alignment_index(doc)
      x <- localignr_alignment_hsp(idx, 1)
      model <- localignr_alignment_columns(x$qseq, x$mid, x$hseq, x$q_from, x$q_to,
                                           x$h_from, x$h_to, x$program)
      expect_true(model$query_axis$valid)
      expect_true(model$subject_axis$valid)
      expect_equal(model$columns$query_start, c(50, 50 + qd * step[1], NA, 50 + qd * 2 * step[1]))
      expect_equal(model$columns$query_end[4], qt)
      expect_equal(model$columns$subject_end[4], ht)
      expect_equal(model$columns$match_class, c("identity", "identity", "gap", "identity"))
      expect_equal(x$query_length, 100)
      expect_equal(x$subject_length, 200)
      expect_equal(as.numeric(parse_blast_xml_to_df(doc)$hit_length), 3 * step[1])
    }
  }
})

test_that("DIAMOND BLASTP and BLASTX use the same XML coordinate model", {
  for (program in c("blastp", "blastx")) {
    end <- if (program == "blastx") 9 else 3
    doc <- .alignment_fixture(program, 1, end, 1, 4)
    expect_equal(parse_alignment_xml_to_df(doc, "DIAMOND"), parse_alignment_xml_to_df(doc, "BLAST"))
    expect_match(render_alignment_for_row(doc, 1), paste0("Query\\s+1\\s+MA-K\\s+", end))
  }
})

test_that("translated wrapping handles codons, reverse coordinates and gap-only blocks", {
  doc <- .alignment_fixture("blastx", 90, 82, 1, 4)
  out <- render_alignment_for_row(doc, 1, width = 1)
  chunks <- strsplit(out, "\n\n", fixed = TRUE)[[1]]
  expect_match(chunks[1], "Query\\s+90\\s+M\\s+88")
  expect_match(chunks[2], "Query\\s+87\\s+A\\s+85")
  expect_match(chunks[3], "Query\\s+-\\s+-\\s+-")
  expect_match(chunks[4], "Query\\s+84\\s+K\\s+82")
})

test_that("missing program is inferred only from exact spans; inconsistent spans remain unknown", {
  m <- localignr_alignment_columns("MA-K", "MA K", "MALK", 1, 9, 1, 4)
  expect_equal(m$query_axis$step, 3L)
  m <- localignr_alignment_columns("MA-K", "MA K", "MALK", 1, 8, 1, 4, "blastx")
  expect_false(m$query_axis$valid)
  expect_true(all(is.na(m$columns$query_start)))
  expect_true(m$subject_axis$valid)
  expect_match(wrap_alignment_with_coords("MA-K", "MA K", "MALK", 1, 8, 1, 4, program = "blastx"),
               "Query coordinates unavailable")
  expect_false(localignr_alignment_axis(c("M", "/", "A"), 1, 7, 3)$valid)
})

test_that("missing midline does not shift report rows or imply positives", {
  m <- localignr_alignment_columns("MK", NA_character_, "MR", 1, 2, 1, 2, "blastp")
  expect_false(m$midline_valid)
  expect_equal(m$columns$match_class, c("identity", "mismatch"))
  doc <- .alignment_fixture("blastp", 1, 3, 1, 4, mid = NULL)
  expect_length(align_strings(doc), 1)
  expect_match(align_strings(doc), "Query:.*MA-K")
})

test_that("document-local keys distinguish repeated IDs and multiple HSPs", {
  doc <- XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastp</BlastOutput_program>',
    '<BlastOutput_iterations><Iteration><Iteration_query-def>same</Iteration_query-def>',
    '<Iteration_hits><Hit><Hit_id>same</Hit_id><Hit_hsps><Hsp/>',
    '<Hsp><Hsp_qseq>AA</Hsp_qseq><Hsp_hseq>AA</Hsp_hseq></Hsp></Hit_hsps></Hit>',
    '</Iteration_hits></Iteration><Iteration><Iteration_query-def>same</Iteration_query-def>',
    '<Iteration_hits><Hit><Hit_id>empty</Hit_id></Hit><Hit><Hit_id>same</Hit_id>',
    '<Hit_hsps><Hsp><Hsp_qseq>KK</Hsp_qseq><Hsp_hseq>KK</Hsp_hseq></Hsp></Hit_hsps>',
    '</Hit></Iteration_hits></Iteration></BlastOutput_iterations></BlastOutput>'),
    asText = TRUE, useInternalNodes = TRUE)
  idx <- localignr_alignment_index(doc)
  expect_equal(idx$keys$query_iteration, c(1L, 1L, 2L))
  expect_equal(idx$keys$hit_index, c(1L, 1L, 2L))
  expect_equal(idx$keys$hsp_index, c(1L, 2L, 1L))
  expect_equal(nrow(parse_blast_xml_to_df(doc)), 3)
  text <- align_strings(doc)
  expect_equal(text[1], "")
  expect_match(text[2], "AA")
  expect_match(text[3], "KK")
  expect_error(localignr_alignment_hsp(idx, 0), "not found")
})

test_that("empty XML produces zero HSP keys and reports", {
  doc <- XML::xmlParse("<BlastOutput><BlastOutput_iterations/></BlastOutput>", asText = TRUE, useInternalNodes = TRUE)
  expect_equal(nrow(localignr_alignment_index(doc)$keys), 0)
  expect_equal(nrow(parse_blast_xml_to_df(doc)), 0)
  expect_equal(align_strings(doc), character())
})

test_that("large genomic coordinates keep the three alignment lines synchronized", {
  out <- wrap_alignment_with_coords("AC", "||", "AC", 10000001, 10000002, 1, 2, program = "blastn")
  lines <- strsplit(out, "\n", fixed = TRUE)[[1L]]
  expect_equal(as.integer(regexpr("AC", lines[1L], fixed = TRUE)),
               as.integer(regexpr("||", lines[2L], fixed = TRUE)))
  expect_equal(as.integer(regexpr("AC", lines[1L], fixed = TRUE)),
               as.integer(regexpr("AC", lines[3L], fixed = TRUE)))
})

test_that("positive substitutions are based on the supplied midline, not a guessed matrix", {
  m <- localignr_alignment_columns("MKV", "M+ ", "MRA", 1, 3, 1, 3, "blastp")
  expect_equal(m$columns$match_class, c("identity", "positive", "mismatch"))
})

test_that('signed translated frames orient native intervals without changing raw endpoints', {
  for (program in c('blastn','blastp','blastx','tblastn','tblastx')) {
    steps <- localignr_alignment_steps(program)
    for (frame in c(-2,2)) for (descending in c(FALSE,TRUE)) {
      q <- c(10,10+4*steps[1]-1); h <- c(20,20+4*steps[2]-1)
      if(descending) { q <- rev(q); h <- rev(h) }
      m <- localignr_alignment_columns('MAKT','MAKT','MAKT',q[1],q[2],h[1],h[2],program,frame,frame)
      for (axis in 1:2) {
        ends <- list(q,h)[[axis]]
        expected <- if(steps[axis]==3) sort(ends,decreasing=frame<0) else ends
        side <- c('query','subject')[axis]
        expect_equal(m$columns[[paste0(side,'_start')]][1],expected[1])
        expect_equal(tail(m$columns[[paste0(side,'_end')]],1),expected[2])
      }
    }
  }
  expect_equal(localignr_alignment_oriented(1021,1338,-1,TRUE)$from,1338)
  expect_equal(localignr_alignment_oriented(1021,1338,-1,TRUE)$to,1021)
})
