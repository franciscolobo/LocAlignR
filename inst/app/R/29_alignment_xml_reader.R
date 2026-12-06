# Read the legacy outfmt 5 XML used by BLAST and DIAMOND. BLAST+ may
# concatenate complete documents when processing multiple query batches.
# Never recover a partially parsed tree or deduplicate query identifiers.
localignr_xml_error <- function(message) {
  stop(structure(list(message = message, call = NULL),
                 class = c("localignr_xml_error", "error", "condition")))
}

localignr_read_alignment_xml <- function(path, progress=NULL) {
  fail <- localignr_xml_error
  if (length(path) != 1L || is.na(path) || !file.exists(path) ||
      dir.exists(path) || is.na(file.size(path)) || file.size(path) == 0) {
    fail("Alignment XML file is missing or empty.")
  }
  parse <- function(file, as_text = FALSE) {
    XML::xmlParse(file, asText = as_text, useInternalNodes = TRUE,
                  replaceEntities = FALSE, xinclude = FALSE, validate = FALSE,
                  error = XML::xmlErrorCumulator(immediate = FALSE),
                  options = XML::NONET)
  }
  root <- function(doc) {
    r <- XML::xmlRoot(doc)
    if (!identical(XML::xmlName(r), "BlastOutput") ||
        length(XML::getNodeSet(r, "./BlastOutput_iterations")) != 1L) {
      fail("Expected BLAST/DIAMOND outfmt 5 XML (BlastOutput with one iterations container).")
    }
    r
  }
  # Fast path: retain ordinary documents exactly as parsed, without
  # renumbering (including the ordinary single-document DIAMOND case).
  localignr_progress_emit(progress, "Reading and validating XML")
  ordinary <- tryCatch(parse(path), error = identity)
  if (!inherits(ordinary, "error")) {
    root(ordinary)
    return(ordinary)
  }

  # Only try the multi-batch path for the actual BLAST format: each XML
  # declaration begins a new line. Do not attempt generic XML repair.
  lines <- tryCatch(readLines(path, warn = FALSE, encoding = "UTF-8"), error = function(e) {
    fail(paste("Cannot read alignment XML:", conditionMessage(e)))
  })
  starts <- grep("^[[:blank:]]*<\\?xml[[:blank:]]", lines)
  if (length(starts) < 2L) {
    fail(paste("Invalid alignment XML:", conditionMessage(ordinary)))
  }
  if (starts[1L] > 1L && any(nzchar(trimws(lines[seq_len(starts[1L] - 1L)])))) {
    fail("Unexpected content before the first BLAST XML document.")
  }
  ends <- c(starts[-1L] - 1L, length(lines))
  # Compare every non-query, non-iteration root field across batches.
  # The first document's query-level header is retained, just as in a
  # normal multi-query BlastOutput. Iteration query fields are unchanged.
  query_fields <- c("BlastOutput_query-ID", "BlastOutput_query-def",
                    "BlastOutput_query-len", "BlastOutput_query-seq")
  serialize <- function(node) {
    # Node serialization does not need its own XML declaration.
    sub("^<\\?xml[^>]*\\?>[[:space:]]*", "",
        XML::saveXML(node, prefix = character(), indent = FALSE))
  }
  header <- NULL
  first_children <- NULL
  merged_batches <- vector("list", length(starts))
  total <- 0L
  localignr_progress_emit(progress, "Normalizing BLAST XML batches", 0L, length(starts))
  for (i in seq_along(starts)) {
    batch <- tryCatch(parse(paste(lines[starts[i]:ends[i]], collapse = "\n"), TRUE),
                      error = function(e) {
                        fail(sprintf("Invalid BLAST XML batch %d of %d: %s",
                                     i, length(starts), conditionMessage(e)))
                      })
    r <- root(batch)
    children <- XML::getNodeSet(r, "./*")
    tags <- vapply(children, XML::xmlName, character(1))
    if (anyDuplicated(tags) || length(XML::xmlAttrs(r))) {
      fail(sprintf("Unsupported BLAST XML header in batch %d.", i))
    }
    keep <- !tags %in% c(query_fields, "BlastOutput_iterations")
    current_header <- setNames(vapply(children[keep], serialize, character(1)), tags[keep])
    if (i == 1L) {
      header <- current_header
      first_children <- setNames(vapply(children[tags != "BlastOutput_iterations"],
                                         serialize, character(1)), tags[tags != "BlastOutput_iterations"])
      first_tags <- tags
    } else if (!identical(header, current_header)) {
      fail(sprintf("Incompatible BLAST XML headers in batch %d (program, version, database, parameters or other metadata differ).", i))
    }
    container <- XML::getNodeSet(r, "./BlastOutput_iterations")[[1L]]
    iterations <- XML::getNodeSet(container, "./*")
    if (!length(iterations) || any(vapply(iterations, XML::xmlName, character(1)) != "Iteration")) {
      fail(sprintf("Missing or unexpected iterations in BLAST XML batch %d.", i))
    }
    # Replace only the ordinal, never the original query ID or description.
    merged_batches[[i]] <- vapply(iterations, function(iter) {
      nums <- XML::getNodeSet(iter, "./Iteration_iter-num")
      if (length(nums) != 1L || !grepl("^[0-9]+$", XML::xmlValue(nums[[1L]]))) {
        fail(sprintf("Missing or invalid iteration number in BLAST XML batch %d.", i))
      }
      total <<- total + 1L
      text <- serialize(iter)
      pattern <- "<Iteration_iter-num>[0-9]+</Iteration_iter-num>"
      if (!grepl(pattern, text)) fail("Cannot normalize BLAST iteration number.")
      sub(pattern, sprintf("<Iteration_iter-num>%d</Iteration_iter-num>", total), text)
    }, character(1))
    localignr_progress_emit(progress, "Normalizing BLAST XML batches", i, length(starts))
  }
  # Reconstruct a single XML tree, retaining the order of root fields and
  # query iterations. The NCBI DTD is not needed by LocAlignR's XPath reader.
  # Write once to a temporary file instead of repeatedly growing a string.
  merged <- tempfile("localignr_merged_", fileext = ".xml")
  on.exit(unlink(merged), add = TRUE)
  con <- file(merged, open = "wb")
  tryCatch({
    writeLines(c('<?xml version="1.0" encoding="UTF-8"?>', '<BlastOutput>'), con, useBytes = TRUE)
    for (tag in first_tags) {
      if (tag == "BlastOutput_iterations") {
        writeLines("<BlastOutput_iterations>", con, useBytes = TRUE)
        for (batch in merged_batches) writeLines(enc2utf8(batch), con, useBytes = TRUE)
        writeLines("</BlastOutput_iterations>", con, useBytes = TRUE)
      } else {
        writeLines(enc2utf8(first_children[[tag]]), con, useBytes = TRUE)
      }
    }
    writeLines("</BlastOutput>", con, useBytes = TRUE)
  }, finally = close(con))
  localignr_progress_emit(progress, "Validating normalized XML")
  result <- tryCatch(parse(merged), error = function(e) {
    fail(paste("Cannot parse normalized BLAST XML:", conditionMessage(e)))
  })
  r <- root(result)
  if (length(XML::getNodeSet(r, "./BlastOutput_iterations/Iteration")) != total) {
    fail("Normalized BLAST XML has an unexpected iteration count.")
  }
  message(sprintf("[XML] Merged %d BLAST XML documents (%d query iterations).", length(starts), total))
  result
}
