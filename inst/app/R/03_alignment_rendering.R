# R/03_alignment_rendering.R

slice_str <- function(s, width = 40) {
  if (!nzchar(s)) return(character(0))
  starts <- seq(1, nchar(s), by = width)
  ends   <- pmin(starts + width - 1, nchar(s))
  substring(s, starts, ends)
}

wrap_alignment <- function(q, m, h, width = 40) {
  qv <- slice_str(q, width)
  mv <- slice_str(m, width)
  hv <- slice_str(h, width)

  n <- max(length(qv), length(mv), length(hv))
  if (n == 0) return("")

  qv <- c(qv, rep("", n - length(qv)))
  mv <- c(mv, rep("", n - length(mv)))
  hv <- c(hv, rep("", n - length(hv)))

  paste(
    vapply(seq_len(n), function(i) {
      paste0(
        "Query:   ", qv[i], "\n",
        "Midline: ", mv[i], "\n",
        "Hit:     ", hv[i]
      )
    }, character(1)),
    collapse = "\n\n"
  )
}

# Displays alignment plus coordinates
wrap_alignment_with_coords <- function(qseq, mid, hseq,
                                       q_from, q_to, h_from, h_to,
                                       width = 40, program = NA_character_, q_frame=NA_real_, h_frame=NA_real_) {
  if (length(width) != 1L || !is.finite(width) || width < 1 || width != floor(width))
    stop("Alignment width must be a positive integer.")
  if (length(qseq) != 1L || length(hseq) != 1L || is.na(qseq) || is.na(hseq) ||
      !nzchar(qseq) || !nzchar(hseq)) return("Alignment sequence is missing.")
  endpoints <- suppressWarnings(as.numeric(c(q_from, q_to, h_from, h_to)))
  if (length(endpoints) != 4L || any(!is.finite(endpoints))) return("Alignment coordinates are missing.")
  if (nchar(qseq) != nchar(hseq)) return("Alignment sequences have different lengths.")
  model <- localignr_alignment_columns(qseq, mid, hseq, endpoints[1L], endpoints[2L],
                                       endpoints[3L], endpoints[4L], program, q_frame, h_frame)
  cols <- model$columns
  coord <- function(x, first = TRUE) {
    x <- x[!is.na(x)]
    if (!length(x)) return("-")
    format(if (first) x[1L] else tail(x, 1L), scientific = FALSE, trim = TRUE)
  }
  # Keep the midline and both sequence rows aligned for long genomic coordinates.
  coord_width <- max(6L, nchar(format(endpoints, scientific = FALSE, trim = TRUE)))
  fmt_query <- paste0("Query %", coord_width, "s  %s  %", coord_width, "s")
  fmt_subject <- paste0("Sbjct %", coord_width, "s  %s  %", coord_width, "s")
  chunks <- lapply(seq(1L, nrow(cols), by = width), function(start) {
    end <- min(start + width - 1L, nrow(cols))
    x <- cols[start:end, , drop = FALSE]
    paste0(sprintf(fmt_query, coord(x$query_start), paste0(x$query, collapse = ""), coord(x$query_end, FALSE)), "\n",
           paste0(strrep(" ", coord_width + 8L), paste0(x$midline, collapse = "")), "\n",
           sprintf(fmt_subject, coord(x$subject_start), paste0(x$subject, collapse = ""), coord(x$subject_end, FALSE)))
  })
  notes <- character()
  if (!model$query_axis$valid) notes <- c(notes, paste("Query coordinates unavailable:", model$query_axis$reason))
  if (!model$subject_axis$valid) notes <- c(notes, paste("Subject coordinates unavailable:", model$subject_axis$reason))
  paste(c(notes, unlist(chunks)), collapse = "\n\n")
}
