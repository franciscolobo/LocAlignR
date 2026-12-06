# inst/app/R/10_user_preferences.R

user_preferences_file <- file.path(
  tools::R_user_dir("LocAlignR", which = "config"),
  "user_preferences.yml"
)

ensure_user_preferences_dir <- function() {
  dir.create(dirname(user_preferences_file), recursive = TRUE, showWarnings = FALSE)
}

load_user_preferences <- function(path = user_preferences_file) {
  if (!file.exists(path)) {
    return(list())
  }

  x <- tryCatch(yaml::read_yaml(path), error = function(e) list())
  if (!is.list(x)) list() else x
}

save_user_preferences <- function(prefs, path = user_preferences_file) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  tmp <- tempfile(".preferences-", tmpdir=dirname(path))
  on.exit(unlink(tmp), add=TRUE)
  yaml::write_yaml(prefs, tmp)
  if (!file.rename(tmp, path)) stop("Unable to save user preferences: ", path)

  invisible(NULL)
}

build_current_preferences <- function(input, params = list()) {
  list(
    aligner = input$aligner %||% "BLAST",
    program = input$program %||% "",
    database = input$db %||% "",
    evalue = input$eval %||% "1e-5",
    preset = input$aligner_preset %||% "",
    show_advanced_params = isTRUE(input$show_advanced_params),
    parameters = params
  )
}

# Presentation preferences are separate from saved search parameters.
localignr_display_columns <- function() {
  c(query_no="Query number", query_ID="Query ID", hit_ID="Hit ID / description",
    identity="Identity (%)", pct_cov="Query span (%)", bitscore="Bit score", eval="E-value",
    hit_length="Query span (native units)", hsp_q_begin="Query begin", hsp_q_end="Query end",
    hsp_h_begin="Subject begin", hsp_h_end="Subject end", taxon_name="Scientific name",
    taxon_id="TaxID", taxon_domain="Domain", taxon_superkingdom="Superkingdom",
    taxon_kingdom="Kingdom", taxon_phylum="Phylum", taxon_class="Class", taxon_order="Order",
    taxon_family="Family", taxon_genus="Genus", taxon_species="Species", taxon_lineage="Lineage")
}
localignr_display_defaults <- function() {
  list(columns=c("hit_ID", "query_no", "identity", "pct_cov", "bitscore", "eval", "taxon_name"),
       page_size=10L, bars=TRUE, scheme="match", width=40L, font=13L,
       overview_color="identity", overview_sort="bitscore", overview_limit=30L,
       overview_scope="all", architecture_mode="ribbons", architecture_color="identity", architecture_emphasis="highlight", auto_select=TRUE, inspector="pairwise", split=40L)
}
localignr_normalize_display <- function(x=NULL) {
  d <- localignr_display_defaults()
  if (!is.list(x)) return(d)
  enum <- function(v, choices, fallback) {
    if (is.character(v) && length(v)==1L && !is.na(v) && v %in% choices) v else fallback
  }
  number <- function(v, lo, hi, fallback) {
    if (is.numeric(v) && length(v)==1L && is.finite(v) && v==floor(v) && v>=lo && v<=hi) as.integer(v) else fallback
  }
  flag <- function(v, fallback) if (is.logical(v) && length(v)==1L && !is.na(v)) v else fallback
  if ("columns" %in% names(x)) {
    v <- x$columns
    if (is.null(v) || is.character(v) || (is.list(v) && all(vapply(v, is.character, logical(1)))))
      d$columns <- unique(c("hit_ID", intersect(as.character(unlist(v)), names(localignr_display_columns()))))
  }
  p <- number(x$page_size, 5, 100, d$page_size)
  if (p %in% c(5L,10L,25L,50L,100L)) d$page_size <- p
  d$bars <- flag(x$bars,d$bars)
  d$scheme <- enum(x$scheme,c("match","plain","properties","clustal"),d$scheme)
  d$width <- number(x$width,20,120,d$width)
  d$font <- number(x$font,10,22,d$font)
  d$overview_color <- enum(x$overview_color,c("identity","bitscore","evalue","taxonomy"),d$overview_color)
  d$overview_sort <- enum(x$overview_sort,c("identity","bitscore","evalue","coverage"),d$overview_sort)
  d$overview_limit <- number(x$overview_limit,10,100,d$overview_limit)
  d$overview_scope <- enum(x$overview_scope,c("all","filtered"),d$overview_scope)
  d$architecture_mode <- enum(x$architecture_mode,c("ribbons","dotplot"),d$architecture_mode)
  d$architecture_color <- enum(x$architecture_color,c("identity","bitscore","hsp"),d$architecture_color)
  d$architecture_emphasis <- enum(x$architecture_emphasis,c("all","highlight","selected"),d$architecture_emphasis)
  d$auto_select <- flag(x$auto_select,d$auto_select)
  d$inspector <- enum(x$inspector,c("pairwise","overview","architecture"),d$inspector)
  d$split <- number(x$split,25,65,d$split)
  d
}

# Merge only the requested preference fields, preserving the other settings.
localignr_update_preferences <- function(fields, path=user_preferences_file) {
  prefs <- load_user_preferences(path)
  prefs[names(fields)] <- fields
  save_user_preferences(prefs,path)
  invisible(prefs)
}
