.export_fixture <- function() {
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastx</BlastOutput_program><BlastOutput_iterations>',
    '<Iteration><Iteration_query-def>query &amp; test</Iteration_query-def><Iteration_query-len>60</Iteration_query-len><Iteration_hits>',
    '<Hit><Hit_id>subject</Hit_id><Hit_len>20</Hit_len><Hit_hsps><Hsp>',
    '<Hsp_bit-score>25.1234</Hsp_bit-score><Hsp_evalue>1.234567e-10</Hsp_evalue>',
    '<Hsp_query-from>30</Hsp_query-from><Hsp_query-to>19</Hsp_query-to><Hsp_hit-from>4</Hsp_hit-from><Hsp_hit-to>7</Hsp_hit-to>',
    '<Hsp_query-frame>-1</Hsp_query-frame><Hsp_hit-frame>0</Hsp_hit-frame>',
    '<Hsp_identity>3</Hsp_identity><Hsp_positive>3</Hsp_positive><Hsp_gaps>2</Hsp_gaps><Hsp_align-len>5</Hsp_align-len>',
    '<Hsp_qseq>MA-KT</Hsp_qseq><Hsp_hseq>MAT-T</Hsp_hseq><Hsp_midline>MA  T</Hsp_midline>',
    '</Hsp></Hit_hsps></Hit></Iteration_hits></Iteration></BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

test_that("FASTA preserves alignment gaps and translated native coordinate metadata", {
  h <- localignr_alignment_hsp(localignr_alignment_index(.export_fixture()),1L)
  aligned <- localignr_hsp_fasta(h, width=3L)
  expect_equal(aligned[c(2,3,5,6)], c("MA-","KT","MAT","-T"))
  expect_match(aligned[1], "query_q1_hit1_hsp1 coordinates=30..19 (nt) frame=-1", fixed=TRUE)
  expect_match(aligned[4], "subject_q1_hit1_hsp1 coordinates=4..7 (aa)", fixed=TRUE)
  ungapped <- localignr_hsp_fasta(h, ungapped=TRUE)
  expect_equal(ungapped[c(2,4)], c("MAKT","MATT"))
  expect_match(ungapped[1], "representation=ungapped_HSP", fixed=TRUE)
  h$query_id <- "a\n>bad"
  expect_false(grepl("\n", localignr_hsp_fasta(h)[1], fixed=TRUE))
  h$qseq <- NA_character_
  expect_error(localignr_hsp_fasta(h), "Valid aligned")
})

test_that("plain text includes coordinates and selected HSP statistics", {
  h <- localignr_alignment_hsp(localignr_alignment_index(.export_fixture()),1L)
  text <- paste(localignr_hsp_plain_text(h), collapse="\n")
  expect_match(text, "MA-KT", fixed=TRUE)
  expect_match(text, "MAT-T", fixed=TRUE)
  expect_match(text, "coordinates=30..19 (nt)", fixed=TRUE)
  expect_match(text, "Alignment columns: 5", fixed=TRUE)
})

test_that("delimited exports retain XML ordinals, precise E-values and metadata", {
  doc <- .export_fixture(); idx <- localignr_alignment_index(doc)
  df <- parse_blast_xml_to_df(doc)
  meta <- data.frame(id="subject", taxon_name="Example, taxon", stringsAsFactors=FALSE)
  out <- localignr_export_results(df,idx,meta)
  expect_equal(out$xml_row,1L)
  expect_equal(out$eval,"1.234567e-10")
  expect_equal(out$query_span_native,12)
  expect_equal(out$query_span_pct,20)
  expect_equal(out$identity_pct,60)
  expect_equal(out$taxon_name,"Example, taxon")
  for (sep in c(",", "\t")) {
    f <- tempfile(); localignr_write_delimited(out,f,sep)
    back <- utils::read.table(f,sep=sep,header=TRUE,quote='"',comment.char="",colClasses="character")
    expect_equal(back$eval,out$eval)
    expect_equal(back$taxon_name,out$taxon_name)
    unlink(f)
  }
  expect_error(localignr_export_results(df[FALSE,],idx,meta), "different lengths")
})
