.workspace_fixture <- function() {
  hsp <- function(score, e, id=8) sprintf(paste0('<Hsp><Hsp_bit-score>%s</Hsp_bit-score><Hsp_evalue>%s</Hsp_evalue>',
    '<Hsp_identity>%s</Hsp_identity><Hsp_align-len>10</Hsp_align-len><Hsp_query-from>1</Hsp_query-from><Hsp_query-to>10</Hsp_query-to>',
    '<Hsp_hit-from>1</Hsp_hit-from><Hsp_hit-to>10</Hsp_hit-to></Hsp>'),score,e,id)
  hit <- function(...) paste0('<Hit><Hit_id>duplicate</Hit_id><Hit_def>Test &amp; description</Hit_def><Hit_len>20</Hit_len><Hit_hsps>',paste0(...,collapse=''),'</Hit_hsps></Hit>')
  iter <- function(...) paste0('<Iteration><Iteration_query-def>query</Iteration_query-def><Iteration_query-len>20</Iteration_query-len><Iteration_hits>',paste0(...,collapse=''),'</Iteration_hits></Iteration>')
  XML::xmlParse(paste0('<BlastOutput><BlastOutput_program>blastp</BlastOutput_program><BlastOutput_iterations>',
    iter(hit(hsp(20,'1e-5'),hsp(30,'1e-8')),hit(hsp(100,'1e-20'))),iter(hit(hsp(40,'1e-10'))),
    '</BlastOutput_iterations></BlastOutput>'),asText=TRUE,useInternalNodes=TRUE)
}

test_that('workspace initial selection and previous/next hit use XML ordinals', {
  idx <- localignr_alignment_index(.workspace_fixture())
  expect_equal(localignr_workspace_order(idx),c(3L,4L,2L,1L))
  order <- localignr_workspace_hit_order(idx)
  expect_equal(order,c(3L,4L,2L))
  expect_equal(localignr_workspace_hit_position(idx,order,1L),3L)
  expect_equal(localignr_workspace_step(idx,order,1L,-1L),4L)
  expect_equal(localignr_workspace_step(idx,order,3L,-1L),3L)
  expect_equal(localignr_workspace_step(idx,order,3L,1L),4L)
  expect_equal(localignr_workspace_step(idx,integer(),1L,1L),integer())
  expect_false(localignr_workspace_valid_row(NULL,4L))
  expect_false(localignr_workspace_valid_row(1.5,4L))
  expect_false(localignr_workspace_valid_row(5L,4L))
  expect_equal(localignr_workspace_identity(idx),rep(80,4))
  expect_equal(localignr_workspace_span(idx),rep(50,4))
})

test_that('interactive SVG exposes stable HSP IDs and highlights the selected one', {
  idx <- localignr_alignment_index(.workspace_fixture())
  model <- localignr_overview_prepare(localignr_overview_rows(idx,1L,1:4),20)
  html <- as.character(localignr_overview_view(model,selected_row=2L,interactive=TRUE))
  expect_match(html,'class="lar-hsp-segment lar-hsp-selected" data-xml-row="2"',fixed=TRUE)
  expect_match(html,'data-xml-row="3"',fixed=TRUE)
  expect_false(grepl('data-xml-row="4"',html,fixed=TRUE))
  expect_match(html,'tabindex="0" role="button"',fixed=TRUE)
  expect_false(grepl('data-xml-row',as.character(localignr_overview_view(model)),fixed=TRUE))
})

test_that('workspace table retains raw numeric statistics and stable row order', {
  idx <- localignr_alignment_index(.workspace_fixture())
  df <- parse_blast_xml_to_df(.workspace_fixture())
  widget <- render_alignment_results_dt(df,empty_subject_meta(),workspace=list(
    identity=localignr_workspace_identity(idx),span=localignr_workspace_span(idx),query_no=idx$keys$query_iteration,
    description=rep('<script>bad</script>',4),selected=3L))
  expect_equal(widget$x$options$buttons[[1]]$extend,"colvis")
  expect_equal(widget$x$options$pageLength,10L)
  expect_equal(df$bitscore,c('20','30','100','40'))
  expect_true("inspect" %in% attr(widget$x,"colnames"))
  expect_true("identity" %in% attr(widget$x,"colnames"))
})

test_that('compact metrics distinguish native coordinate span from alignment length', {
  idx <- localignr_alignment_index(.workspace_fixture())
  h <- localignr_alignment_hsp(idx,1L)
  html <- as.character(localignr_workspace_metrics(h))
  expect_match(html,'80.0%',fixed=TRUE)
  expect_match(html,'50.0%',fixed=TRUE)
  expect_match(html,'Query 1–10',fixed=TRUE)
})

test_that('display preferences hide taxonomy ranks without removing them from the table', {
  idx <- localignr_alignment_index(.workspace_fixture())
  df <- parse_blast_xml_to_df(.workspace_fixture())
  meta <- data.frame(id=unique(df$hit_ID),taxon_name="Example",taxon_phylum="Example phylum",stringsAsFactors=FALSE)
  prefs <- localignr_normalize_display(list(page_size=25L,bars=FALSE))
  widget <- render_alignment_results_dt(df,meta,workspace=list(
    identity=localignr_workspace_identity(idx),span=localignr_workspace_span(idx),query_no=idx$keys$query_iteration,
    description=rep("Example",nrow(df)),selected=3L,preferences=prefs))
  cols <- attr(widget$x,"colnames")
  expect_true("taxon_phylum" %in% cols)
  hidden <- unlist(lapply(Filter(function(x) identical(x$visible,FALSE),widget$x$options$columnDefs),function(x) x$targets))
  # DT includes the row-name column in its metadata; targets are zero-based.
  expect_identical(cols[[1L]], " ")
  expect_true((which(cols=="taxon_phylum") - 1L) %in% hidden)
  expect_false((which(cols=="taxon_name") - 1L) %in% hidden)
  expect_false((which(cols=="hit_ID") - 1L) %in% hidden)
  expect_false((which(cols=="inspect") - 1L) %in% hidden)
  expect_equal(widget$x$options$pageLength,25L)
})

test_that('inspector toolbars expose only essential selection, Display and Export', {
  # Source-level regression check for the inspector UI contract.
  ui_file <- file.path(dirname(.app_r_dir), 'ui', 'main_tabs.R')
  src <- paste(readLines(ui_file, warn=FALSE), collapse='\n')
  expect_false(grepl('lar-pairwise-goto|pairwise_jump|overview_nav_toggle|architecture_nav_toggle|overview_nav_status|architecture_nav_status', src))
  for (view in c('pairwise', 'overview', 'architecture')) {
    for (menu in c('display', 'export')) {
      expect_match(src, paste0('lar_toolbar_button("lar-', view, '-', menu, '"'), fixed=TRUE)
    }
  }
  expect_match(src, 'lar_toolbar_panel("lar-architecture-display",\n                    selectInput("architecture_mode","View"', fixed=TRUE)
  matches <- gregexpr('selectInput("architecture_mode"', src, fixed=TRUE)[[1L]]
  expect_equal(sum(matches > 0L), 1L)
  global_ui <- paste(readLines(file.path(dirname(.app_r_dir), "ui.R"), warn=FALSE), collapse="\n")
  expect_match(global_ui, 'id="lar-focus-results"', fixed=TRUE)
  expect_false(grepl('id="lar-focus-results"', src, fixed=TRUE))
  expect_match(src, 'id="lar-max-taxonomy"', fixed=TRUE)
  expect_match(src, 'id="lar-max-inspector"', fixed=TRUE)
})


test_that("sidebar toggle stays in the global header; annotation is in summary", {
  root <- dirname(.app_r_dir)
  ui <- paste(readLines(file.path(root, "ui.R"), warn=FALSE), collapse="\n")
  expect_match(ui, 'class="lar-global-header",\n    tags$button(type="button", id="lar-focus-results"', fixed=TRUE)
  expect_equal(sum(gregexpr('id="lar-focus-results"', ui, fixed=TRUE)[[1L]] > 0L), 1L)
  expect_false(grepl('lar-hide-sidebar|lar-sidebar-actions', ui))
  expect_match(ui, '`aria-expanded`="true"', fixed=TRUE)
  expect_match(ui, '`aria-controls`="lar-global-sidebar"', fixed=TRUE)
  js <- paste(readLines(file.path(root, "www", "alignment-workspace.js"), warn=FALSE), collapse="\n")
  expect_match(js, "classList.toggle('lar-focus-row')", fixed=TRUE)
  expect_match(js, "b.setAttribute('aria-expanded', String(!hidden))", fixed=TRUE)
  expect_match(js, "b.setAttribute('aria-label', label)", fixed=TRUE)
  expect_false(grepl('lar-hide-sidebar|b.hidden', js))
  tabs <- paste(readLines(file.path(root, "ui", "main_tabs.R"), warn=FALSE), collapse="\n")
  expect_match(tabs, 'textOutput("workspace_counts", inline=TRUE),\n              textOutput("taxonomy_annotation_status", inline=TRUE)', fixed=TRUE)
  server <- paste(readLines(file.path(root, "server.R"), warn=FALSE), collapse="\n")
  expect_match(server, 'paste("Annotation database:", row$name)', fixed=TRUE)
})
