# Internal BLAST XML (outfmt 5) model, also used for DIAMOND XML.
# Row IDs are document-local ordinals, not query descriptions/accessions.
localignr_alignment_text <- function(node, tag) {
  x <- XML::getNodeSet(node, tag)
  if (!length(x)) return(NA_character_)
  as.character(XML::xmlValue(x[[1L]]))
}

localignr_alignment_number <- function(node, tag) {
  suppressWarnings(as.numeric(localignr_alignment_text(node, tag)))
}

localignr_alignment_index <- function(xml_doc) {
  iterations <- XML::getNodeSet(xml_doc, "//Iteration")
  # Collect per-hit blocks and flatten once (avoid copying a growing HSP
  # list for every hit in large search results).
  blocks <- list()
  for (i in seq_along(iterations)) {
    hits <- XML::getNodeSet(iterations[[i]], "Iteration_hits//Hit")
    for (j in seq_along(hits)) {
      hsps <- XML::getNodeSet(hits[[j]], ".//Hsp")
      n <- length(hsps)
      if (!n) next
      blocks[[length(blocks) + 1L]] <- list(
        nodes = as.list(hsps), query = rep(list(iterations[[i]]), n),
        hit = rep(list(hits[[j]]), n), qi = rep.int(i, n),
        hi = rep.int(j, n), si = seq_len(n))
    }
  }
  flatten <- function(name) {
    unlist(lapply(blocks, `[[`, name), recursive = FALSE, use.names = FALSE)
  }
  nodes <- as.list(flatten("nodes")); query <- as.list(flatten("query")); hit <- as.list(flatten("hit"))
  qi <- as.integer(flatten("qi")); hi <- as.integer(flatten("hi")); si <- as.integer(flatten("si"))
  program <- tolower(localignr_alignment_text(XML::xmlRoot(xml_doc), "BlastOutput_program"))
  list(program = program, nodes = nodes, query = query, hit = hit,
       keys = data.frame(xml_row = seq_along(nodes), query_iteration = qi,
                         hit_index = hi, hsp_index = si))
}

# Known program takes precedence over inference, including DIAMOND blastx.
# For legacy XML lacking a recognized program, infer only exact 1x/3x spans.
localignr_alignment_steps <- function(program) {
  if (length(program) != 1L || is.na(program)) return(c(NA_integer_, NA_integer_))
  switch(tolower(program), blastn = c(1L, 1L), blastp = c(1L, 1L),
         blastx = c(3L, 1L), tblastn = c(1L, 3L), tblastx = c(3L, 3L),
         c(NA_integer_, NA_integer_))
}

# Translated XML may report ascending native bounds even for negative frames.
# Preserve raw fields elsewhere; use oriented endpoints only for display/mapping.
localignr_alignment_direction <- function(from, to, frame=NA_real_, translated=FALSE) {
  if (!length(frame)) frame <- NA_real_
  use_frame <- is.finite(frame) & frame %in% c(-3,-2,-1,1,2,3) &
    (isTRUE(translated) | from==to)
  ifelse(use_frame, sign(frame), ifelse(to<from,-1,1))
}
localignr_alignment_oriented <- function(from,to,frame=NA_real_,translated=FALSE) {
  direction <- localignr_alignment_direction(from,to,frame,translated)
  list(from=ifelse(direction<0,pmax(from,to),pmin(from,to)),
       to=ifelse(direction<0,pmin(from,to),pmax(from,to)),direction=direction)
}

# Each non-gap column has inclusive biological start/end coordinates.
# Invalid or unsupported spans never produce invented coordinates.
localignr_alignment_axis <- function(residues, from, to, step = NA_integer_) {
  n <- length(residues)
  empty <- function(reason) list(start = rep(NA_real_, n), end = rep(NA_real_, n),
                                 step = step, valid = FALSE, reason = reason)
  if (length(from) != 1L || length(to) != 1L ||
      !is.finite(from) || !is.finite(to) || min(from, to) < 1 ||
      from != floor(from) || to != floor(to)) return(empty("missing or invalid endpoints"))
  if (any(residues %in% c("/", "\\"))) return(empty("frameshift alignment not supported"))
  keep <- which(residues != "-")
  if (!length(keep)) return(empty("no residues"))
  span <- abs(to - from) + 1
  if (is.na(step)) {
    inferred <- span / length(keep)
    if (!inferred %in% c(1, 3)) return(empty("cannot infer coordinate step"))
    step <- as.integer(inferred)
  }
  if (!step %in% c(1, 3) || span != length(keep) * step)
    return(empty("endpoints do not match residue count and coordinate step"))
  direction <- if (to < from) -1 else 1
  start <- end <- rep(NA_real_, n)
  start[keep] <- from + direction * step * (seq_along(keep) - 1)
  end[keep] <- start[keep] + direction * (step - 1)
  list(start = start, end = end, step = step, valid = TRUE, reason = "")
}

localignr_alignment_columns <- function(qseq, mid, hseq, q_from, q_to,
                                        h_from, h_to, program = NA_character_,
                                        q_frame=NA_real_, h_frame=NA_real_) {
  present <- function(x) length(x) == 1L && !is.na(x) && nzchar(x)
  if (!present(qseq) || !present(hseq)) stop("Alignment sequence is missing.")
  if (nchar(qseq) != nchar(hseq)) stop("Alignment sequences have different lengths.")
  n <- nchar(qseq)
  # Missing or malformed midlines are not evidence for positive substitutions.
  mid_valid <- present(mid) && nchar(mid) == n
  if (!mid_valid) mid <- strrep(" ", n)
  q <- strsplit(qseq, "", fixed = TRUE)[[1L]]
  h <- strsplit(hseq, "", fixed = TRUE)[[1L]]
  m <- strsplit(mid, "", fixed = TRUE)[[1L]]
  steps <- localignr_alignment_steps(program)
  qe <- localignr_alignment_oriented(q_from,q_to,q_frame,isTRUE(steps[1L]==3L))
  he <- localignr_alignment_oriented(h_from,h_to,h_frame,isTRUE(steps[2L]==3L))
  qa <- localignr_alignment_axis(q, qe$from, qe$to, steps[1L])
  ha <- localignr_alignment_axis(h, he$from, he$to, steps[2L])
  cls <- ifelse(q == "-" | h == "-", "gap",
                ifelse(toupper(q) == toupper(h), "identity",
                       ifelse(mid_valid & m == "+", "positive", "mismatch")))
  # An X can be an unknown residue. Only label a masked identity when
  # the protein midline explicitly supports the opposite known residue.
  if (mid_valid && isTRUE(tolower(program) %in% c('blastp','blastx','tblastn','tblastx'))) {
    uq <- toupper(q); uh <- toupper(h); um <- toupper(m)
    known <- c(strsplit('ACDEFGHIKLMNPQRSTVWY', '')[[1L]], '*')
    masked <- (uq == 'X' & uh %in% known & um == uh) |
              (uh == 'X' & uq %in% known & um == uq)
    cls[masked] <- 'masked identity'
  }
  list(columns = data.frame(column = seq_len(n), query = q, midline = m, subject = h,
                            query_start = qa$start, query_end = qa$end,
                            subject_start = ha$start, subject_end = ha$end,
                            match_class = cls, stringsAsFactors = FALSE),
       query_axis = qa, subject_axis = ha, midline_valid = mid_valid)
}

# Extract one HSP on demand; do not expand every HSP into per-column data.
localignr_alignment_hsp <- function(index, row_index) {
  if (length(row_index) != 1L || !is.finite(row_index) || row_index != floor(row_index) ||
      row_index < 1L || row_index > length(index$nodes)) stop("Selected alignment was not found in the XML.")
  hsp <- index$nodes[[row_index]]
  iter <- index$query[[row_index]]; hit <- index$hit[[row_index]]
  text <- function(tag) localignr_alignment_text(hsp, tag)
  num <- function(tag) localignr_alignment_number(hsp, tag)
  list(key = index$keys[row_index, , drop = FALSE], program = index$program,
       query_id = localignr_alignment_text(iter, "Iteration_query-def"),
       subject_id = localignr_alignment_text(hit, "Hit_id"),
       query_length = localignr_alignment_number(iter, "Iteration_query-len"),
       subject_length = localignr_alignment_number(hit, "Hit_len"),
       qseq = text("Hsp_qseq"), mid = text("Hsp_midline"), hseq = text("Hsp_hseq"),
       q_from = num("Hsp_query-from"), q_to = num("Hsp_query-to"),
       h_from = num("Hsp_hit-from"), h_to = num("Hsp_hit-to"),
       q_frame = num("Hsp_query-frame"), h_frame = num("Hsp_hit-frame"),
       bitscore = num("Hsp_bit-score"), evalue = num("Hsp_evalue"),
       identity = num("Hsp_identity"), positives = num("Hsp_positive"),
       gaps = num("Hsp_gaps"), alignment_length = num("Hsp_align-len"))
}
