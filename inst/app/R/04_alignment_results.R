# inst/app/R/04_alignment_results.R
#
# Aligner-agnostic result handling: input validation, query materialization,
# BLAST-XML parsing (used by both BLAST and DIAMOND, since DIAMOND's
# --outfmt 5 emits the same schema), results-table rendering, alignment
# display, and report export (HTML + Excel).

validate_alignment_inputs <- function(input, use_upload) {
  if (identical(input$input_mode, "upload")) {
    shiny::validate(shiny::need(isTRUE(use_upload), "Please choose a FASTA file."))
  } else {
    shiny::validate(shiny::need(nzchar(trimws(input$query)), "Please paste a sequence."))
  }
}

# Backward compatibility
validate_blast_inputs <- validate_alignment_inputs

make_query_signature <- function(input, use_upload) {
  if (isTRUE(use_upload)) {
    paste0("file:", digest::digest(file = input$fasta$datapath, algo = "md5"))
  } else {
    trimws(input$query)
  }
}

materialize_query_fasta <- function(input, use_upload) {
  if (isTRUE(use_upload)) {
    path <- normalizePath(input$fasta$datapath)
    list(
      path = path,
      cleanup = function() {
        invisible(NULL)
      }
    )
  } else {
    tmp <- tempfile(fileext = ".fa")
    q <- trimws(input$query)

    # Ensure a FASTA header exists
    if (startsWith(q, ">")) {
      writeLines(q, tmp)
    } else {
      writeLines(paste0(">Query\n", q), tmp)
    }

    list(
      path = tmp,
      cleanup = function() {
        if (file.exists(tmp)) unlink(tmp)
        invisible(NULL)
      }
    )
  }
}

parse_blast_xml_to_df <- function(xml_doc) {
  # Always return a data.frame with these columns, even if there are no hits.
  empty_df <- function() {
    data.frame(
      query_ID = character(),
      hit_ID = character(),
      hsp_q_begin = character(),
      hsp_q_end = character(),
      hsp_h_begin = character(),
      hsp_h_end = character(),
      hit_length = character(),
      query_fraction = character(),
      bitscore = character(),
      eval = character(),
      stringsAsFactors = FALSE
    )
  }

  get_text1 <- function(node, path) {
    x <- XML::getNodeSet(node, path)
    if (!length(x)) return(NA_character_)
    XML::xmlValue(x[[1]])
  }

  index <- localignr_alignment_index(xml_doc)
  if (!length(index$nodes)) return(empty_df())
  rows <- lapply(seq_along(index$nodes), function(i) {
    hsp_node <- index$nodes[[i]]
    query_ID <- get_text1(index$query[[i]], "Iteration_query-def")
    hit_ID <- get_text1(index$hit[[i]], "Hit_id")
    query_length <- suppressWarnings(as.numeric(get_text1(index$query[[i]], "Iteration_query-len")))
    bitscore_raw <- get_text1(hsp_node, "Hsp_bit-score")
    eval_raw <- get_text1(hsp_node, "Hsp_evalue")
    q_begin_raw <- get_text1(hsp_node, "Hsp_query-from")
    q_end_raw <- get_text1(hsp_node, "Hsp_query-to")
    h_begin_raw <- get_text1(hsp_node, "Hsp_hit-from")
    h_end_raw <- get_text1(hsp_node, "Hsp_hit-to")
    eval_num <- signif(suppressWarnings(as.numeric(eval_raw)), digits = 3)
    # Preserve the legacy hit_length definition: inclusive query span in
    # native query units, not the number of alignment columns.
    hit_length_num <- suppressWarnings(abs(as.numeric(q_end_raw) - as.numeric(q_begin_raw)) + 1)
    qfrac <- if (is.finite(hit_length_num / query_length)) round(hit_length_num / query_length, 2) else NA_real_
    data.frame(query_ID = query_ID, hit_ID = hit_ID,
               hsp_q_begin = q_begin_raw, hsp_q_end = q_end_raw,
               hsp_h_begin = h_begin_raw, hsp_h_end = h_end_raw,
               hit_length = as.character(hit_length_num), query_fraction = as.character(qfrac),
               bitscore = bitscore_raw, eval = as.character(eval_num), stringsAsFactors = FALSE)
  })

  if (!length(rows)) return(empty_df())

  out <- plyr::rbind.fill(rows)
  if (is.null(out)) empty_df() else out
}

parse_alignment_xml_to_df <- function(xml_doc, aligner = "BLAST") {
  aligner <- toupper(aligner %||% "BLAST")

  switch(
    aligner,
    "BLAST" = parse_blast_xml_to_df(xml_doc),
    "DIAMOND" = parse_blast_xml_to_df(xml_doc),
    stop("Unsupported aligner: ", aligner)
  )
}

.render_blast_results_dt_impl <- function(df, subject_meta, taxonomy_columns = character(), workspace = NULL) {
  merged <- localignr_join_subject_meta(df, subject_meta)

  right_cols <- setdiff(names(merged), names(df))
  meta_cols  <- setdiff(right_cols, c("id", ".join"))

  tt <- if (nrow(merged)) {
    vapply(seq_len(nrow(merged)), function(i) {
      if (length(meta_cols)) build_tt_row(merged[i, meta_cols, drop = FALSE]) else "No metadata"
    }, character(1))
  } else {
    character(0)
  }

  display <- df

  if (length(tt)) {
    display$hit_ID <- sprintf(
      '<span data-toggle="tooltip" data-html="true" title="%s">%s</span>',
      htmltools::htmlEscape(tt, attribute = TRUE), htmltools::htmlEscape(df$hit_ID)
    )
  } else {
    display$hit_ID <- htmltools::htmlEscape(df$hit_ID)
  }

  display <- display |>
    dplyr::mutate(
      hsp_q_begin    = suppressWarnings(as.integer(hsp_q_begin)),
      hsp_q_end      = suppressWarnings(as.integer(hsp_q_end)),
      hsp_h_begin    = suppressWarnings(as.integer(hsp_h_begin)),
      hsp_h_end      = suppressWarnings(as.integer(hsp_h_end)),
      hit_length     = suppressWarnings(as.integer(hit_length)),
      query_fraction = suppressWarnings(as.numeric(query_fraction)),
      pct_cov        = round(query_fraction * 100, 2),
      bitscore       = suppressWarnings(as.numeric(bitscore)),
      eval           = suppressWarnings(signif(as.numeric(eval), digits = 3))
    )

  cols <- c(
    query_ID    = "Query ID",
    hsp_q_begin = "Query begin",
    hsp_q_end   = "Query end",
    hit_ID      = "Hit ID",
    hsp_h_begin = "Hit begin",
    hsp_h_end   = "Hit end",
    hit_length  = "Aligned length",
    pct_cov     = "%cov",
    bitscore    = "Bit Score",
    eval        = "e-value"
  )

  if (!is.null(workspace)) taxonomy_columns <- grep("^taxon_", names(merged), value=TRUE)
  taxonomy_columns <- intersect(taxonomy_columns, grep("^taxon_", names(merged), value = TRUE))
  for (nm in taxonomy_columns) display[[nm]] <- merged[[nm]]
  cols <- c(cols, stats::setNames(sub("^taxon_", "Taxon ", taxonomy_columns), taxonomy_columns))
  if (!is.null(workspace)) {
    cols["hit_length"] <- "Query span (native units)"
    if ("taxon_name" %in% names(cols)) cols["taxon_name"] <- "Scientific name"
    display$inspect <- sprintf('<button type="button" class="btn btn-default btn-xs lar-inspect-row" data-xml-row="%d" aria-label="View HSP %d">View</button>', seq_len(nrow(display)), seq_len(nrow(display)))
    display$identity <- workspace$identity
    display$pct_cov <- workspace$span
    display$query_no <- workspace$query_no
    description <- workspace$description
    show_desc <- !is.na(description) & nzchar(description) & description != df$hit_ID
    show_desc[is.na(show_desc)] <- FALSE
    display$hit_ID[show_desc] <- paste0(display$hit_ID[show_desc],
      '<span class="lar-hit-description" title="',
      htmltools::htmlEscape(description[show_desc], attribute=TRUE), '">',
      htmltools::htmlEscape(description[show_desc]), '</span>')
    cols <- c(inspect="Inspect", query_no="Query", hit_ID="Hit ID", identity="Identity (%)", pct_cov="Query span (%)", bitscore="Bit Score", eval="e-value", cols[!names(cols) %in% c("hit_ID","pct_cov","bitscore","eval")])
  }
  display <- display[names(cols)]

  # e-value is a raw double, so browsers display its full imprecise binary
  # representation (e.g. 3.699999999999998e-158) rather than the 3
  # significant digits already applied upstream in parse_blast_xml_to_df().
  # Rendering (not rounding) is the fix: keep the column numeric so
  # sorting and the numeric range filter still work correctly, and use a
  # JS renderer to *display* it via toExponential(2) -- e.g. "3.70e-158".
  eval_col_index <- which(names(cols) == "eval")

  defs <- list(list(targets=eval_col_index, render=DT::JS(
    "function(data, type, row) {",
    "  if (type !== 'display' || data === null) return data;",
    "  return Number(data).toExponential(2);", "}")))
  opts <- list(pageLength=10, searchHighlight=TRUE, columnDefs=defs,
    drawCallback=DT::JS("$('body').tooltip({selector:'[data-toggle=\"tooltip\"]', container:'body', html:true});"))
  if (!is.null(workspace)) {
    prefs <- localignr_normalize_display(workspace$preferences)
    hidden <- which(!names(cols) %in% c("inspect", prefs$columns))
    opts$columnDefs <- c(defs, list(list(targets=c(0L,hidden), visible=FALSE),
      list(targets=c(0L,which(names(cols)=="inspect")), orderable=FALSE, searchable=FALSE)))
    percent_bar <- DT::JS("function(data,type){",
      "if(type !== 'display' || data === null || data === '') return data;",
      "var n=Number(data); if(!Number.isFinite(n)) return '';",
      "return '<span class=\"lar-pct\" style=\"--lar-pct:'+Math.max(0,Math.min(100,n))+'%\">'+n.toFixed(1)+'%</span>';", "}")
    if (prefs$bars) opts$columnDefs <- c(opts$columnDefs,list(list(targets=which(names(cols) %in% c("identity","pct_cov")),render=percent_bar)))
    opts$order <- list(list(which(names(cols)=="bitscore"), "desc"), list(eval_col_index,"asc"))
    opts$scrollX <- TRUE
    opts$dom <- "Blfrtip"
    opts$buttons <- list(list(extend="colvis",text="Columns", columns=which(!names(cols) %in% c("inspect","hit_ID"))))
    opts$drawCallback <- DT::JS("function() {",
      "$('body').tooltip({selector:'[data-toggle=\"tooltip\"]', container:'body', html:true});",
      "if(window.Shiny) Shiny.setInputValue('alignmentResults_page_size',this.api().page.len());", "}")
    opts$pageLength <- prefs$page_size
    opts$lengthMenu <- c(5L,10L,25L,50L,100L)
  }
  widget <- DT::datatable(
    display,
    rownames = TRUE,
    colnames = unname(cols),
    escape = setdiff(c(" ", unname(cols)), c("Hit ID", "Inspect")),
    selection = if (is.null(workspace)) "single" else list(mode="single", selected=workspace$selected),
    filter = "top",
    extensions = if (is.null(workspace)) character() else "Buttons",
    options = opts
  )
  if (is.null(workspace)) DT::formatRound(widget, "pct_cov", digits = 2) else widget
}

render_alignment_results_dt <- function(df, subject_meta, taxonomy_columns = character(), workspace = NULL) {
  .render_blast_results_dt_impl(df = df, subject_meta = subject_meta, taxonomy_columns = taxonomy_columns, workspace = workspace)
}

render_blast_results_dt <- function(df, subject_meta) {
  .render_blast_results_dt_impl(df = df, subject_meta = subject_meta)
}

render_clicked_summary_table <- function(row, subject_meta) {
  idraw <- as.character(row$hit_ID)
  key   <- canon_id(idraw)

  meta_rows <- subject_meta[localignr_match_subjects(idraw, subject_meta$id), , drop = FALSE]
  meta_cols <- setdiff(names(subject_meta), "id")

  tt <- if (nrow(meta_rows)) build_tt_row(meta_rows[, meta_cols, drop = FALSE]) else "No metadata"

  id_disp <- sprintf(
    '<span data-toggle="tooltip" data-html="true" title="%s">%s</span>',
    htmltools::htmlEscape(tt, attribute = TRUE), htmltools::htmlEscape(idraw)
  )

  data.frame(
    Field = c(
      "Query ID", "Hit ID",
      "Query begin", "Query end",
      "Hit begin", "Hit end",
      "Aligned length", "Query aln fraction",
      "Bit Score", "e-value"
    ),
    Value = c(
      as.character(row$query_ID),
      id_disp,
      as.character(row$hsp_q_begin),
      as.character(row$hsp_q_end),
      as.character(row$hsp_h_begin),
      as.character(row$hsp_h_end),
      as.character(row$hit_length),
      as.character(row$query_fraction),
      as.character(row$bitscore),
      as.character(row$eval)
    ),
    stringsAsFactors = FALSE
  )
}

render_alignment_for_row <- function(xml_doc, row_index, width = 40, index = NULL) {
  if (is.null(index)) index <- localignr_alignment_index(xml_doc)
  shiny::validate(shiny::need(length(row_index) == 1L && is.finite(row_index) &&
                               row_index == floor(row_index) && row_index >= 1L &&
                               row_index <= length(index$nodes),
                             "Selected alignment was not found in the XML."))
  hsp <- localignr_alignment_hsp(index, row_index)
  wrap_alignment_with_coords(hsp$qseq, hsp$mid, hsp$hseq,
                             hsp$q_from, hsp$q_to, hsp$h_from, hsp$h_to,
                             width = width, program = hsp$program, q_frame=hsp$q_frame, h_frame=hsp$h_frame)
}

align_strings <- function(xml_doc, width = 40) {
  index <- localignr_alignment_index(xml_doc)
  # Read each HSP independently; absent sequences/midlines must never shift
  # the alignment associated with a subsequent report row.
  vapply(index$nodes, function(node) {
    q <- localignr_alignment_text(node, "Hsp_qseq")
    m <- localignr_alignment_text(node, "Hsp_midline")
    h <- localignr_alignment_text(node, "Hsp_hseq")
    if (is.na(q) || is.na(h) || !nzchar(q) || !nzchar(h)) return("")
    if (is.na(m)) m <- strrep(" ", nchar(q))
    wrap_alignment(q, m, h, width = width)
  }, character(1))
}

build_and_save_alignment_html_report <- function(file, xml_doc, df, subject_meta) {
  merged <- localignr_join_subject_meta(df, subject_meta)

  right_cols <- setdiff(names(merged), names(df))
  meta_cols  <- setdiff(right_cols, c("id", ".join"))

  al_vec <- align_strings(xml_doc, width = 40)
  if (length(al_vec) != nrow(df)) {
    length(al_vec) <- nrow(df)
    al_vec[is.na(al_vec)] <- ""
  }

  tip_vec <- vapply(seq_len(nrow(merged)), function(i) {
    meta_txt <- if (length(meta_cols)) build_text_row(merged[i, meta_cols, drop = FALSE]) else "No metadata"
    paste(c("Metadata:", meta_txt, "", "Alignment:", al_vec[i] %||% ""), collapse = "\n")
  }, character(1))

  display <- df %>%
    dplyr::mutate(
      hsp_q_begin    = suppressWarnings(as.integer(hsp_q_begin)),
      hsp_q_end      = suppressWarnings(as.integer(hsp_q_end)),
      hsp_h_begin    = suppressWarnings(as.integer(hsp_h_begin)),
      hsp_h_end      = suppressWarnings(as.integer(hsp_h_end)),
      hit_length     = suppressWarnings(as.integer(hit_length)),
      query_fraction = suppressWarnings(as.numeric(query_fraction)),
      bitscore       = suppressWarnings(as.numeric(bitscore)),
      eval           = suppressWarnings(as.numeric(eval))
    )

  esc_tip <- htmltools::htmlEscape(tip_vec, attribute = TRUE)
  display$hit_ID <- sprintf(
    '<span class="tt" data-tip="%s">%s</span>',
    esc_tip, htmltools::htmlEscape(display$hit_ID)
  )

  cols <- c(
    query_ID       = "Query ID",
    hit_ID         = "Hit ID",
    hsp_q_begin    = "Query begin",
    hsp_q_end      = "Query end",
    hsp_h_begin    = "Hit begin",
    hsp_h_end      = "Hit end",
    hit_length     = "Aligned length",
    query_fraction = "Query aln fraction",
    bitscore       = "Bit Score",
    eval           = "e-value"
  )
  display <- display[names(cols)]

  # Same fix as the interactive results table: e-value is a raw double, so
  # the browser displays its full imprecise binary representation (e.g.
  # 3.699999999999998e-158) unless we tell it how to render (not round) the
  # value. Column stays numeric; only the displayed string changes.
  eval_col_index <- which(names(cols) == "eval")

  widget <- DT::datatable(
    display,
    rownames = TRUE,
    colnames = unname(cols),
    escape = setdiff(c(" ", unname(cols)), "Hit ID"),
    selection = "none",
    filter = "top",
    options = list(
      pageLength = 20,
      searchHighlight = TRUE,
      columnDefs = list(
        list(
          targets = eval_col_index,
          render = DT::JS(
            "function(data, type, row) {",
            "  if (type !== 'display' || data === null) return data;",
            "  return Number(data).toExponential(2);",
            "}"
          )
        )
      )
    )
  ) %>% DT::formatRound("query_fraction", digits = 2)

  tooltip_css <- htmltools::tags$style(htmltools::HTML("
    .tt{position:relative; cursor:help;}
    .tt:hover::after{
      content: attr(data-tip);
      position:absolute; left:0; top:100%;
      z-index:9999;
      white-space: pre;
      font-family: 'Courier New', Courier, monospace;
      font-size: 12px;
      background:#111; color:#fff;
      padding:8px 10px; border-radius:4px;
      box-shadow:0 2px 8px rgba(0,0,0,.3);
      margin-top:6px; min-width:300px; max-width:70vw;
    }
    .tt:hover::before{
      content:''; position:absolute; left:10px; top:100%;
      border:6px solid transparent; border-bottom-color:#111; transform: translateY(-12px);
    }
  "))

  widget <- htmlwidgets::prependContent(widget, tooltip_css)
  htmlwidgets::saveWidget(widget, file, selfcontained = TRUE, title = "Alignment results")
}

# Backward compatibility
build_and_save_html_report <- build_and_save_alignment_html_report

#' Build and save the alignment results table as a formatted Excel workbook.
#'
#' Mirrors build_and_save_alignment_html_report()'s data assembly (same
#' metadata join via canon_id, same alignment-block reuse via align_strings()),
#' but writes a self-contained .xlsx instead of an HTML widget: core hit
#' columns, joined subject metadata columns, and a monospaced Alignment column
#' per row.

build_and_save_alignment_xlsx_report <- function(file, xml_doc, df, subject_meta) {
  merged <- localignr_join_subject_meta(df, subject_meta)

  right_cols <- setdiff(names(merged), names(df))
  meta_cols  <- setdiff(right_cols, c("id", ".join"))

  al_vec <- align_strings(xml_doc, width = 60)
  if (length(al_vec) != nrow(df)) {
    length(al_vec) <- nrow(df)
    al_vec[is.na(al_vec)] <- ""
  }

  out <- df %>%
    dplyr::mutate(
      hsp_q_begin    = suppressWarnings(as.integer(hsp_q_begin)),
      hsp_q_end      = suppressWarnings(as.integer(hsp_q_end)),
      hsp_h_begin    = suppressWarnings(as.integer(hsp_h_begin)),
      hsp_h_end      = suppressWarnings(as.integer(hsp_h_end)),
      hit_length     = suppressWarnings(as.integer(hit_length)),
      query_fraction = suppressWarnings(as.numeric(query_fraction)),
      pct_cov        = round(query_fraction * 100, 2),
      bitscore       = suppressWarnings(as.numeric(bitscore)),
      eval           = suppressWarnings(as.numeric(eval))
    )

  core_cols <- c(
    query_ID    = "Query ID",
    hit_ID      = "Hit ID",
    hsp_q_begin = "Query begin",
    hsp_q_end   = "Query end",
    hsp_h_begin = "Hit begin",
    hsp_h_end   = "Hit end",
    hit_length  = "Aligned length",
    pct_cov     = "%cov",
    bitscore    = "Bit Score",
    eval        = "e-value"
  )

  out <- out[names(core_cols)]
  names(out) <- unname(core_cols)

  if (length(meta_cols)) {
    meta_block <- merged[meta_cols]
    names(meta_block) <- meta_cols
    out <- cbind(out, meta_block)
  }

  out$Alignment <- al_vec

  wb <- openxlsx::createWorkbook()
  openxlsx::addWorksheet(wb, "Alignment results")

  openxlsx::writeDataTable(
    wb, "Alignment results",
    x = out,
    tableStyle = "TableStyleLight9",
    withFilter = TRUE
  )

  align_col <- which(names(out) == "Alignment")

  openxlsx::addStyle(
    wb, "Alignment results",
    style = openxlsx::createStyle(fontName = "Courier New", wrapText = TRUE, valign = "top"),
    rows = seq_len(nrow(out)) + 1,
    cols = align_col,
    gridExpand = TRUE
  )

  non_align_cols <- setdiff(seq_len(ncol(out)), align_col)
  openxlsx::setColWidths(wb, "Alignment results", cols = non_align_cols, widths = "auto")
  openxlsx::setColWidths(wb, "Alignment results", cols = align_col, widths = 80)

  openxlsx::freezePane(wb, "Alignment results", firstRow = TRUE)

  openxlsx::saveWorkbook(wb, file, overwrite = TRUE)
}
