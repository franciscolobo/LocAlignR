# Exports for one selected HSP and the complete returned HSP table.
# Native coordinates are retained; translated alignments export the aligned
# amino-acid strings, not inferred nucleotide sequences.
localignr_export_header_text <- function(x) {
  if (length(x) != 1L || is.na(x)) return("unknown")
  gsub("[[:cntrl:]]", " ", as.character(x))
}

localignr_hsp_export_header <- function(hsp, side) {
  stopifnot(side %in% c("query", "subject"))
  query <- identical(side, "query")
  coords <- if (query) c(hsp$q_from, hsp$q_to) else c(hsp$h_from, hsp$h_to)
  frame <- if (query) hsp$q_frame else hsp$h_frame
  id <- if (query) hsp$query_id else hsp$subject_id
  program <- tolower(localignr_export_header_text(hsp$program))
  unit <- if (program == "blastn" || (query && program %in% c("blastx", "tblastx")) ||
              (!query && program %in% c("tblastn", "tblastx"))) "nt" else if (
                program %in% c("blastp", "blastx", "tblastn", "tblastx")) "aa" else "native"
  fmt <- function(x) if (length(x) != 1L || is.na(x)) "unknown" else format(x, scientific=FALSE, trim=TRUE)
  paste0(side, "_q", hsp$key$query_iteration, "_hit", hsp$key$hit_index,
         "_hsp", hsp$key$hsp_index, " coordinates=", fmt(coords[1L]), "..", fmt(coords[2L]),
         " (", unit, ") frame=", fmt(frame), " program=", program,
         " id=", localignr_export_header_text(id))
}

localignr_hsp_fasta <- function(hsp, ungapped=FALSE, width=60L) {
  stopifnot(length(width)==1L, is.finite(width), width==floor(width), width>=1L)
  seqs <- c(hsp$qseq, hsp$hseq)
  if (length(seqs)!=2L || anyNA(seqs) || any(!grepl("^[A-Za-z*.-]+$", seqs)) ||
      nchar(seqs[1L])!=nchar(seqs[2L])) stop("Valid aligned query and subject sequences are required.")
  if (isTRUE(ungapped)) seqs <- gsub("[-.]", "", seqs)
  if (any(!nzchar(seqs))) stop("Cannot export an empty HSP sequence.")
  wrap <- function(s) {
    starts <- seq.int(1L, nchar(s), by=width)
    substring(s, starts, pmin(starts+width-1L, nchar(s)))
  }
  type <- if (isTRUE(ungapped)) "ungapped_HSP" else "aligned_HSP"
  c(paste0(">", localignr_hsp_export_header(hsp,"query"), " representation=",type), wrap(seqs[1L]),
    paste0(">", localignr_hsp_export_header(hsp,"subject"), " representation=",type), wrap(seqs[2L]))
}

localignr_hsp_plain_text <- function(hsp, width=40L) {
  c("LocAlignR selected HSP", localignr_hsp_export_header(hsp,"query"),
    localignr_hsp_export_header(hsp,"subject"),
    paste("Bit score:", hsp$bitscore, "| E-value:", hsp$evalue),
    paste("Identities:", hsp$identity, "| Positives:", hsp$positives,
          "| Gaps:", hsp$gaps, "| Alignment columns:", hsp$alignment_length), "",
    localignr_pairwise_text(hsp, width))
}

# Join metadata without filtering or rounding the raw XML statistics.
localignr_export_results <- function(df, index, subject_meta) {
  if (nrow(df)!=nrow(index$keys)) stop("Results and XML HSP index have different lengths.")
  raw <- function(tag) vapply(index$nodes, localignr_alignment_text, character(1), tag=tag)
  out <- df
  out$bitscore <- raw("Hsp_bit-score")
  out$eval <- raw("Hsp_evalue")
  out$query_fraction <- NULL
  out$hit_length <- NULL
  out$query_span_native <- abs(as.numeric(out$hsp_q_end)-as.numeric(out$hsp_q_begin))+1
  qlen <- vapply(index$query, localignr_alignment_number, numeric(1), tag="Iteration_query-len")
  out$query_length <- qlen
  out$subject_length <- vapply(index$hit, localignr_alignment_number, numeric(1), tag="Hit_len")
  out$query_span_pct <- ifelse(is.finite(qlen)&qlen>0, 100*out$query_span_native/qlen, NA_real_)
  out$alignment_length <- raw("Hsp_align-len")
  out$identities <- raw("Hsp_identity")
  out$positives <- raw("Hsp_positive")
  out$gaps <- raw("Hsp_gaps")
  out$query_frame <- raw("Hsp_query-frame")
  out$subject_frame <- raw("Hsp_hit-frame")
  out$identity_pct <- 100*as.numeric(out$identities)/ifelse(as.numeric(out$alignment_length)>0,as.numeric(out$alignment_length),NA_real_)
  out$program <- rep(index$program, nrow(out))
  localignr_join_subject_meta(cbind(index$keys,out), subject_meta)
}

localignr_write_delimited <- function(data, file, sep=",") {
  stopifnot(sep %in% c(",", "\t"))
  utils::write.table(data, file=file, sep=sep, row.names=FALSE, col.names=TRUE,
                     quote=TRUE, qmethod="double", na="NA", fileEncoding="UTF-8")
}
