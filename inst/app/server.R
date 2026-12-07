# server.R

library(shiny)
library(shinybusy)
library(XML)
library(dplyr)
library(DT)
library(yaml)
library(processx)
library(digest)
library(htmltools)
library(htmlwidgets)
library(shinyFiles)
library(openxlsx)

app_root <- normalizePath(".", winslash = "/", mustWork = TRUE)

# Source helpers
source("R/33_operation_progress.R")
source("R/00_utils.R")
source("R/01_metadata.R")
source("R/02_user_db_registry.R")
source("R/23_alignment_model.R")
source("R/03_alignment_rendering.R")
source("R/24_alignment_pairwise.R")
source("R/25_alignment_overview.R")
source("R/26_alignment_workspace.R")
source("R/27_alignment_architecture.R")
source("R/28_alignment_navigation.R")
source("R/04_alignment_results.R")
source("R/29_alignment_xml_reader.R")
source("R/30_alignment_graphic_export.R")
source("R/31_alignment_data_export.R")
source("R/32_alignment_html_report.R")
source("R/05_blast_run.R")
source("R/06_diamond_run.R")
source("R/07_makeseqdb.R")
source("R/08_aligner_dispatch.R")
source("R/09_aligner_params.R")
source("R/10_search_strategy.R")
source("R/11_user_preferences.R")
source("R/12_job_report.R")
source("R/19_taxonomy_duckdb.R")
source("R/20_taxonomy_composition.R")
source("R/21_taxonomy_picker.R")
source("R/13_taxonomy.R")
source("R/14_taxonomy_build.R")
source("R/15_taxonomy_search.R")
source("R/16_taxonomy_annotation.R")
source("R/17_taxonomy_summary.R")
source("R/22_taxonomy_treemap.R")

source("R/90_diagnostics.R", local = TRUE)
source("R/91_databases.R", local = TRUE)

server <- function(input, output, session) {
  session$onSessionEnded(function() stopApp())
  # Search/upload and their downstream reactive outputs share one notification.
  active_alignment_operation <- NULL
  alignment_stage <- function(stage, completed=NULL, total=NULL, detail=NULL) {
    if (!is.null(active_alignment_operation))
      active_alignment_operation$update(stage,completed,total,detail)
  }
  begin_alignment_operation <- function(title) {
    if (!is.null(active_alignment_operation)) active_alignment_operation$close()
    op <- localignr_operation_progress(title,session)
    active_alignment_operation <<- op
    op$update("Preparing input")
    session$onFlushed(function() {
      op$close()
      if (identical(active_alignment_operation,op)) active_alignment_operation <<- NULL
    }, once=TRUE)
    invisible(op)
  }
  # Outside a search (e.g. lazy output rendering), use a separate indicator.
  alignment_work <- function(stage, work) {
    if (!is.null(active_alignment_operation)) {
      alignment_stage(stage)
      return(work())
    }
    localignr_with_operation(stage,function(update) { update(stage); work() },session)
  }
  operation_error <- function(e) {
    message("[RUN] ",conditionMessage(e))
    if (!inherits(e,"shiny.silent.error") || nzchar(conditionMessage(e)))
      shiny::showNotification(conditionMessage(e),type="error",duration=NULL,session=session)
    invisible(NULL)
  }
  
  # ---- Load persisted user preferences once at startup ----
  user_prefs <- load_user_preferences()
  display_prefs <- reactiveVal(localignr_normalize_display(user_prefs$display))
  output$display_preferences_status <- renderText("Changes are saved only when you click Save and apply settings or Restore defaults.")
  display_revision <- reactiveVal(0L)
  output$display_preferences_ui <- renderUI({
    display_revision()
    p <- display_prefs()
    cols <- localignr_display_columns()
    groups <- list(Identification=c("query_no","query_ID","taxon_name","taxon_id"),
      `Alignment statistics`=c("identity","pct_cov","bitscore","eval","hit_length"),
      Coordinates=c("hsp_q_begin","hsp_q_end","hsp_h_begin","hsp_h_end"),
      `Taxonomic classification`=setdiff(grep("^taxon_",names(cols),value=TRUE),c("taxon_name","taxon_id")))
    tags$div(
      h4("Results table"), p("Hit ID / description and Inspect are always visible. Taxonomic columns are available when annotated. Hidden columns remain in the results data."),
      fluidRow(lapply(seq_along(groups), function(i) column(6,
        checkboxGroupInput(paste0("pref_columns_",i), names(groups)[i], cols[groups[[i]]], selected=intersect(p$columns,groups[[i]]))))),
      fluidRow(column(6, selectInput("pref_page", "Rows per page", c(5,10,25,50,100), selected=p$page_size)),
               column(6, checkboxInput("pref_bars", "Show identity and query span bars",p$bars))),
      hr(), h4("Pairwise alignment"),
      selectInput("pref_scheme", "Default colors", localignr_pairwise_schemes("blastp"), selected=p$scheme),
      fluidRow(column(6, sliderInput("pref_width","Columns per block",20,120,p$width,step=10)),
               column(6, sliderInput("pref_font","Font size (px)",10,22,p$font))),
      hr(), h4("HSP overview"),
      fluidRow(column(6,selectInput("pref_overview_color","Color by",c("Identity"="identity","Bit score"="bitscore","E-value"="evalue","Taxonomic phylum"="taxonomy"),selected=p$overview_color)),
               column(6,selectInput("pref_overview_sort","Rank hits by",c("Best bit score"="bitscore","Lowest E-value"="evalue","Highest HSP identity"="identity","Union query coverage"="coverage"),selected=p$overview_sort))),
      fluidRow(column(6,sliderInput("pref_overview_limit","Maximum displayed hits",10,100,p$overview_limit,step=10)),
               column(6,selectInput("pref_overview_scope","Display scope",c("All returned hits"="all","Follow results-table filters"="filtered"),selected=p$overview_scope))),
      hr(), h4("Alignment architecture"),
      fluidRow(column(6,selectInput("pref_architecture_mode","Default view",c("Connecting ribbons"="ribbons","HSP dot plot"="dotplot"),selected=p$architecture_mode)),
               column(6,selectInput("pref_architecture_color","Color by",c("Identity"="identity","Bit score"="bitscore","HSP"="hsp"),selected=p$architecture_color))),
      selectInput("pref_architecture_emphasis","Default HSP display",c("Highlight selected"="highlight","All HSPs"="all","Selected only"="selected"),selected=p$architecture_emphasis),
      hr(), h4("Workspace"),
      checkboxInput("pref_auto_select","Automatically select best-scoring alignment for new results",p$auto_select),
      selectInput("pref_inspector","Default inspector tab",c("Pairwise alignment"="pairwise","HSP overview"="overview","Alignment architecture"="architecture"),selected=p$inspector),
      sliderInput("pref_split","Results table height (%)",25,65,p$split,step=5))
  })
  apply_display_preferences <- function(p) {
    shiny::updateSliderInput(session,"pairwise_width",value=p$width)
    shiny::updateSliderInput(session,"pairwise_font",value=p$font)
    shiny::updateSelectInput(session,"overview_color",selected=p$overview_color)
    shiny::updateSelectInput(session,"overview_sort",selected=p$overview_sort)
    shiny::updateSelectInput(session,"overview_scope",selected=p$overview_scope)
    shiny::updateSliderInput(session,"overview_limit",value=p$overview_limit)
    shiny::updateSelectInput(session,"architecture_mode",selected=p$architecture_mode)
    shiny::updateSelectInput(session,"architecture_color",selected=p$architecture_color)
    shiny::updateSelectInput(session,"architecture_emphasis",selected=p$architecture_emphasis)
    shiny::updateTabsetPanel(session,"alignment_inspector",selected=p$inspector)
    session$sendCustomMessage("lar-display-split",p$split)
  }
  session$onFlushed(function() apply_display_preferences(isolate(display_prefs())),once=TRUE)
  persist_display <- function(p) {
    p <- localignr_normalize_display(p)
    tryCatch({
      localignr_update_preferences(list(display=p))
      display_prefs(p)
      display_revision(isolate(display_revision())+1L)
      apply_display_preferences(p)
      # Dynamic selector may already exist; restrict choices for nucleotide results.
      if (!is.null(xml_current())) {
        choices <- localignr_pairwise_schemes(alignment_index()$program)
        shiny::updateSelectInput(session,"pairwise_scheme",selected=if(p$scheme %in% choices) p$scheme else "match")
      }
      output$display_preferences_status <- renderText("Settings saved and applied.")
      shiny::showNotification("Display preferences saved.",type="message")
    }, error=function(e) shiny::showNotification(conditionMessage(e),type="error",duration=NULL))
  }
  observeEvent(input$display_save, {
    req(input$pref_page,input$pref_scheme,input$pref_width,input$pref_font,input$pref_overview_color,
        input$pref_overview_sort,input$pref_overview_limit,input$pref_overview_scope,input$pref_inspector,input$pref_split)
    persist_display(list(columns=as.character(unlist(lapply(1:4,function(i) input[[paste0("pref_columns_",i)]]))),
      page_size=as.integer(input$pref_page),bars=input$pref_bars,scheme=input$pref_scheme,width=input$pref_width,font=input$pref_font,
      overview_color=input$pref_overview_color,overview_sort=input$pref_overview_sort,overview_limit=input$pref_overview_limit,
      overview_scope=input$pref_overview_scope,architecture_mode=input$pref_architecture_mode,architecture_color=input$pref_architecture_color,architecture_emphasis=input$pref_architecture_emphasis,auto_select=input$pref_auto_select,inspector=input$pref_inspector,split=input$pref_split))
  })
  observeEvent(input$display_reset, {
    persist_display(localignr_display_defaults())
  })

  
  restored_param_values <- reactiveVal(user_prefs$parameters %||% list())
  restoring_preferences <- reactiveVal(length(setdiff(names(user_prefs), "display")) > 0)
  
  # ---- Run panel labels ----
  output$run_panel_title <- renderUI({
    "Run alignment"
  })
  
  output$run_action_button <- renderUI({
    aligner <- toupper(input$aligner %||% "BLAST")
    lbl <- if (identical(aligner, "DIAMOND")) "Run DIAMOND" else "Run BLAST"
    actionButton("blast", lbl)
  })
  
  # ---- Dynamic parameter UI ----
  output$aligner_param_controls <- renderUI({
    aligner <- toupper(input$aligner %||% "BLAST")
    program <- input$program %||% NULL
    
    render_aligner_parameter_inputs(
      aligner = aligner,
      program = program,
      show_advanced = isTRUE(input$show_advanced_params),
      values = restored_param_values()
    )
  })
  
  output$aligner_preset_control <- renderUI({
    aligner <- toupper(input$aligner %||% "BLAST")
    
    selectInput(
      "aligner_preset",
      "Preset",
      choices = preset_choices(aligner),
      selected = "Default"
    )
  })
  
  # ---- Apply preset values to visible parameter controls ----
  observeEvent(
    input$aligner_preset,
    {
      if (isTRUE(restoring_preferences())) {
        return(invisible(NULL))
      }
      
      req(input$aligner_preset)
      
      aligner <- toupper(input$aligner)
      
      preset <- get_preset_values(
        aligner,
        input$aligner_preset
      )
      
      defs <- get_aligner_parameter_defs(
        aligner,
        input$program
      )
      
      for (nm in names(preset)) {
        if (!nm %in% names(defs)) next
        
        id <- aligner_param_input_id(nm)
        def <- defs[[nm]]
        
        if (identical(def$input, "numeric")) {
          updateNumericInput(
            session,
            id,
            value = preset[[nm]]
          )
          
        } else if (def$input %in% c("numeric_optional", "numeric_decimal")) {
          updateTextInput(
            session,
            id,
            value = as.character(preset[[nm]])
          )
          
        } else if (identical(def$input, "select")) {
          updateSelectInput(
            session,
            id,
            selected = preset[[nm]]
          )
        }
      }
    },
    ignoreInit = TRUE
  )
  
  # ---- Config + registry ----
  cfg <- load_or_default_config("config.yml")
  log_registry_config(cfg, cfg_file = "config.yml")
  
  seed <- build_seed_registry(cfg)
  user_df0 <- load_user_dbs()
  log_user_db_file(user_db_file, user_df0)
  
  reg0 <- merge_seed_and_user_registry(seed, user_df0)
  log_registry_entries(reg0)
  
  db_registry <- reactiveVal(reg0)

  allowed_db_choices <- function(program, aligner = NULL) {
    reg <- db_registry()
    aligner <- toupper(aligner %||% "BLAST")
    allowed_db_choices_for_program(reg, program, aligner)
  }

  # ---- Diagnostics ----
  wire_diagnostics(input, output, db_registry = db_registry)

  # ---- Databases tab ----
  wire_databases(
    input = input,
    output = output,
    session = session,
    db_registry = db_registry,
    cfg = cfg,
    allowed_db_choices = allowed_db_choices
  )
 
  taxonomy_search_row <- reactive({
    reg <- normalize_registry_df(db_registry())
    if (length(input$db) != 1L || is.na(input$db) || !nzchar(input$db) || input$db %in% c("nr", "nt")) return(NULL)
    row <- reg[reg$name == input$db & reg$backend == tolower(input$aligner %||% "BLAST"), , drop = FALSE]
    if (nrow(row) == 1L && isTRUE(row$has_taxonomy[1L])) as.list(row[1L, ]) else NULL
  })
  taxonomy_search_available <- reactive(!is.null(taxonomy_search_row()))
  output$taxonomy_search_available <- reactive(taxonomy_search_available())
  outputOptions(output, "taxonomy_search_available", suspendWhenHidden = FALSE)
  output$taxonomy_search_status <- renderUI({
    if (taxonomy_search_available()) return(tags$small("Taxonomy-aware local database."))
    if (!identical(input$taxonomy_search_mode %||% "none", "none"))
      return(tags$small(class = "text-danger", "Selected database does not support taxonomy filtering. Select None or change database."))
    NULL
  })
  taxonomy_restore_request <- reactiveVal(NULL)
  collect_taxonomy_search <- function(db_res) {
    tryCatch({
      mode <- input$taxonomy_search_mode %||% "none"
      restore <- taxonomy_restore_request()
      if (!identical(mode, "none") && !is.null(restore) &&
          !identical(restore$serial, picker_cache$last_restore))
        stop("Saved taxonomy selection is waiting for its database. Select the saved database or turn filtering off.")
      filter <- localignr_taxonomy_filter(mode, input$taxonomy_search_ids)
      if (!is.null(filter) && isTRUE(db_res$has_taxonomy) && !isTRUE(db_res$remote)) {
        picker <- taxonomy_picker_data()
        if (!is.null(picker$error)) stop(picker$error)
        if (is.null(picker$nodes) || !identical(picker$key, picker_cache$ui_key))
          stop("Taxonomy selector is not ready for this database. Wait for the choices to refresh.")
        resolved <- localignr_picker_resolve(filter$ids, picker$nodes, taxonomy_index_for(db_res))
        localignr_picker_filter_preview(picker$nodes, picker$metadata, resolved, filter$mode)
      }
      localignr_taxonomy_search_config(filter, db_res)
    }, error = function(e) shiny::validate(shiny::need(FALSE, conditionMessage(e))))
  }
  restore_taxonomy_search <- function(params, database = NULL, aligner = NULL) {
    filter <- params$taxonomy_filter
    updateSelectInput(session, "taxonomy_search_mode", selected = filter$mode %||% "none")
    ids <- if (is.null(filter) || identical(filter$mode, "none")) character() else
      localignr_taxonomy_filter(filter$mode, filter$ids)$ids
    prev <- isolate(taxonomy_restore_request())
    taxonomy_restore_request(list(serial = (prev$serial %||% 0L) + 1L,
      mode = filter$mode %||% "none", ids = ids, database = database, aligner = aligner))
  }

  # Search strategy import is applied asynchronously after dynamic UI updates.
  pending_strategy <- reactiveVal(NULL)
  
  allowed_db_choices <- function(program, aligner = NULL) {
    reg <- db_registry()
    aligner <- toupper(aligner %||% "BLAST")
    allowed_db_choices_for_program(reg, program, aligner)
  }
  
  # ---- Helper: update parameter inputs from a named parameter list ----
  apply_parameter_values <- function(params) {
    for (nm in setdiff(names(params), "taxonomy_filter")) {
      id <- aligner_param_input_id(nm)
      val <- params[[nm]]
      
      if (is.null(val)) next
      
      updateTextInput(session, id, value = as.character(val))
      updateNumericInput(session, id, value = suppressWarnings(as.numeric(val)))
      updateSelectInput(session, id, selected = as.character(val))
    }
  }
  
  # ---- Helper: persist current UI/search settings ----
  save_current_preferences <- function(params) {
    if (!is.null(params$taxonomy_filter)) params$taxonomy_filter$directory <- NULL
    prefs <- build_current_preferences(input, params = params)
    localignr_update_preferences(prefs)
    logf("[PREFS] Saved user preferences to %s", user_preferences_file)
  }
  
  # ---- Keep program choices synchronized with selected aligner ----
  observeEvent(input$aligner, {
    aligner <- toupper(input$aligner %||% "BLAST")
    choices <- aligner_program_choices(aligner)
    
    selected <- input$program
    if (is.null(selected) || !(selected %in% choices)) {
      selected <- choices[1]
    }
    
    updateSelectInput(session, "program", choices = choices, selected = selected)
  }, ignoreInit = FALSE)
  
  # ---- Keep database choices synchronized with selected program + aligner ----
  observeEvent(list(input$program, input$aligner), {
    req(input$program)
#    cat("[debug DB-sync] program=", input$program, " aligner=", input$aligner, "\n")
  
    aligner <- toupper(input$aligner %||% "BLAST")
    choices <- unique(allowed_db_choices(input$program, aligner))
    
    if (!length(choices)) {
      if (identical(aligner, "DIAMOND")) {
        updateSelectInput(session, "db", choices = character(0), selected = character(0))
        return(invisible(NULL))
      }
      
      choices <- if (input$program %in% c("blastn", "tblastn", "tblastx")) "nt" else "nr"
    }
    
    selected <- input$db
    if (is.null(selected) || !(selected %in% choices)) {
      selected <- choices[1]
    }
    
    updateSelectInput(session, "db", choices = choices, selected = selected)
  }, ignoreInit = FALSE)
  
  # ---- Restore saved user preferences after dynamic UI has initialized ----
  session$onFlushed(function() {
    if (!length(setdiff(names(user_prefs), "display"))) {
      return(invisible(NULL))
    }
    
    aligner <- toupper(user_prefs$aligner %||% "BLAST")
    restoring_preferences(TRUE)
    updateSelectInput(session, "aligner", selected = aligner)
    
    session$onFlushed(function() {
      if (nzchar(user_prefs$program %||% "")) {
        updateSelectInput(session, "program", selected = user_prefs$program)
      }
      
      if (nzchar(user_prefs$database %||% "")) {
        updateSelectInput(session, "db", selected = user_prefs$database)
      }
      
      if (nzchar(user_prefs$evalue %||% "")) {
        updateTextInput(session, "eval", value = as.character(user_prefs$evalue))
      }
      
      if (nzchar(user_prefs$preset %||% "")) {
        updateSelectInput(session, "aligner_preset", selected = user_prefs$preset)
      }
      
      updateCheckboxInput(
        session,
        "show_advanced_params",
        value = isTRUE(user_prefs$show_advanced_params)
      )
      
      params <- user_prefs$parameters %||% list()
      
      session$onFlushed(function() {
        session$onFlushed(function() {
          restored_param_values(user_prefs$parameters %||% list())
          apply_parameter_values(user_prefs$parameters %||% list())
          restore_taxonomy_search(user_prefs$parameters %||% list(), user_prefs$database, user_prefs$aligner)
          
          logf("[PREFS] Loaded user preferences from %s", user_preferences_file)
          restoring_preferences(FALSE)
        }, once = TRUE)
      }, once = TRUE)
      
    }, once = TRUE)
  }, once = TRUE)
  
  # Bind annotation context to the result, not the live database selector.
  result_db <- reactiveVal(NULL)
  # NULL filter is known unfiltered only when provenance is recorded.
  result_search_scope <- reactiveVal(NULL)
  metadata_cache <- new.env(parent = emptyenv())
  taxonomy_cache <- new.env(parent = emptyenv())
  session$onSessionEnded(function() localignr_taxonomy_db_close(taxonomy_cache$index))
  selected_annotation_db <- function() {
    reg <- normalize_registry_df(db_registry())
    if (length(input$db) != 1L || input$db %in% c("nr", "nt")) return(NULL)
    row <- reg[reg$name == input$db, , drop = FALSE]
    if (nrow(row) == 1L) as.list(row[1L, ]) else NULL
  }
  taxonomy_index_for <- function(row) {
    if (is.null(row) || !isTRUE(row$has_taxonomy)) return(NULL)
    directory <- row$taxonomy_dir
    if (length(directory) != 1L || is.na(directory) || !nzchar(directory)) stop("Missing taxonomy directory.")
    if (!identical(taxonomy_cache$directory, directory)) {
      index <- localignr_taxonomy_index(directory)
      localignr_taxonomy_db_close(taxonomy_cache$index)
      taxonomy_cache$index <- index
      taxonomy_cache$directory <- directory
    }
    taxonomy_cache$index
  }
  subject_meta <- reactive({
    row <- result_db()
    df <- parsedresults()
    if (is.null(row)) return(empty_subject_meta())
    path <- row$metadata_path
    key <- if (length(path) == 1L && !is.na(path) && nzchar(path)) path else "NO_METADATA"
    if (!exists(key, envir = metadata_cache, inherits = FALSE))
      assign(key, alignment_work("Loading subject metadata",function() load_subject_meta(path)), envir = metadata_cache)
    meta <- get(key, envir = metadata_cache, inherits = FALSE)
    if (!isTRUE(row$has_taxonomy)) return(meta)
    tryCatch({
      alignment_work("Associating taxonomic annotations",function() {
        mapping <- localignr_taxonomy_read_map(row$taxonomy_map_path)
        localignr_taxonomy_annotate(df$hit_ID, meta, mapping, taxonomy_index_for(row))
      })
    }, error = function(e) {
      showNotification(paste("Taxonomy annotation unavailable:", conditionMessage(e)), type = "warning")
      meta
    })
  })
  # Native server-side Selectize. Read only the selected composition sidecar;
  # cache the observed choices across BLAST/DIAMOND indexes sharing the map.
  picker_cache <- new.env(parent = emptyenv())
  picker_cache$last_restore <- 0L
  picker_cache$max_options <- 50L
  taxonomy_picker_data <- reactive({
    row <- taxonomy_search_row()
    if (is.null(row)) return(list(key = "no-taxonomy", nodes = NULL, error = NULL))
    tryCatch({
      path <- localignr_composition_path(row$taxonomy_map_path)
      info <- file.info(path)
      key <- list(row$taxonomy_map_path, row$taxonomy_dir, info$size, info$mtime)
      if (!identical(key, picker_cache$data_key)) {
        data <- localignr_picker_load(row, taxonomy_index_for(row))
        picker_cache$data <- data
        picker_cache$data_key <- key
      }
      c(list(key = key, error = NULL), picker_cache$data)
    }, error = function(e) list(key = list("error", row$taxonomy_map_path, conditionMessage(e)),
                                nodes = NULL, error = conditionMessage(e)))
  })

  taxonomy_picker_status <- reactiveVal("")
  output$taxonomy_picker_status <- renderText(taxonomy_picker_status())
  observeEvent(list(taxonomy_search_row(), input$db, input$aligner,
                    input$taxonomy_search_mode, taxonomy_restore_request()), {
    restore <- taxonomy_restore_request()
    restoring <- !is.null(restore) && !identical(restore$serial, picker_cache$last_restore)
    mode <- input$taxonomy_search_mode %||% "none"
    # The existing preference/strategy restore first changes aligner/database
    # in the browser. Wait for a valid saved target rather than resolving IDs
    # against a transiently selected different database.
    if (restoring && restore$mode != "none" && nzchar(restore$database %||% "")) {
      target_engine <- tolower(restore$aligner %||% "BLAST")
      reg <- normalize_registry_df(db_registry())
      target_exists <- any(reg$name == restore$database & reg$backend == target_engine)
      if (target_exists && (!identical(input$db, restore$database) ||
          !identical(tolower(input$aligner %||% "BLAST"), target_engine))) {
        taxonomy_picker_status("Waiting for the database specified by the saved search strategy.")
        return()
      }
    }
    if (restoring) mode <- restore$mode
    if (identical(mode, "none") && !restoring) return()
    # When aligner changes, the old database input can briefly still belong
    # to the previous engine. Do not refresh/clear the selection in that gap.
    row <- taxonomy_search_row()
    if (is.null(row) && !restoring) {
      reg <- normalize_registry_df(db_registry())
      old <- reg[reg$name %in% (input$db %||% character()), , drop = FALSE]
      if (nrow(old) == 1L && old$backend != tolower(input$aligner %||% "BLAST")) return()
    }
    ids <- if (restoring) restore$ids else input$taxonomy_search_ids %||% character()
    ids <- unique(as.character(ids))
    ids <- ids[!is.na(ids) & nzchar(ids)]
    # With mode None, a strategy explicitly clears selected taxa, but we do
    # not query DuckDB or send a large set of choices on normal startup.
    picker <- if (identical(mode, "none")) list(key = "none", nodes = NULL) else taxonomy_picker_data()
    if (!restoring && identical(picker$key, picker_cache$ui_key)) return()
    choices <- localignr_picker_empty_choices()
    if (!is.null(picker$nodes)) {
      resolved <- tryCatch(localignr_picker_resolve(ids, picker$nodes, taxonomy_index_for(row)),
        error = function(e) {
          showNotification(paste("Could not resolve saved TaxIDs:", conditionMessage(e)), type = "warning")
          localignr_picker_resolve(ids, picker$nodes)
        })
      choices <- localignr_picker_selected_choices(picker$choices, resolved)
      taxonomy_picker_status(sprintf("%s represented taxonomic nodes; %s mapped sequences.",
        localignr_picker_format_count(nrow(picker$nodes)),
        localignr_picker_format_count(picker$metadata$mapped_sequences)))
    } else {
      resolved <- localignr_picker_resolve(ids, data.frame(taxid = character()))
      choices <- localignr_picker_selected_choices(choices, resolved)
      taxonomy_picker_status(picker$error %||% if (identical(mode, "none")) "" else
        "No taxonomy composition for this database.")
    }
    # Shiny includes the selected values in the first server response, up to
    # maxOptions. Increase that limit only when necessary to restore a long
    # saved list without truncating selections.
    max_options <- max(50L, length(ids) + 10L)
    options <- if (max_options > picker_cache$max_options) list(maxOptions = max_options) else list()
    if (length(options)) picker_cache$max_options <- max_options
    freezeReactiveValue(input, "taxonomy_search_ids")
    updateSelectizeInput(session, "taxonomy_search_ids", choices = choices,
      selected = ids, options = options, server = TRUE)
    picker_cache$ui_key <- picker$key
    if (restoring) picker_cache$last_restore <- restore$serial
  }, ignoreNULL = FALSE, priority = -10)

  taxonomy_picker_selection <- reactive({
    picker <- taxonomy_picker_data()
    if (!is.null(picker$error)) stop(picker$error)
    if (is.null(picker$nodes)) stop("Select a taxonomy-aware local database.")
    resolved <- localignr_picker_resolve(input$taxonomy_search_ids %||% character(),
      picker$nodes, taxonomy_index_for(taxonomy_search_row()))
    list(picker = picker, resolved = resolved)
  })
  output$taxonomy_filter_preview <- renderUI({
    mode <- input$taxonomy_search_mode %||% "none"
    if (identical(mode, "none")) return(NULL)
    tryCatch({
      restore <- taxonomy_restore_request()
      if (!is.null(restore) && !identical(restore$serial, picker_cache$last_restore))
        return(tags$small("Select the saved database to restore the filter, or choose None."))
      if ("1" %in% (input$taxonomy_search_ids %||% character())) {
        return(tags$small(
          class = "text-danger",
          paste(
            "TaxID 1 cannot be used as a search filter.",
            "Remove it or select None to search the entire database."
          )
        ))
      }
      s <- taxonomy_picker_selection()
      if (!nrow(s$resolved)) return(tags$small("Select at least one taxon to preview the filter."))
      p <- localignr_picker_filter_preview(s$picker$nodes, s$picker$metadata, s$resolved, mode)
      fmt <- localignr_picker_format_count
      tags$div(class = "well well-sm",
        tags$strong(sprintf("Mapped sequences satisfying filter: %s / %s (%.2f%% of mapped)",
          fmt(p$retained_mapped), fmt(p$mapped), 100 * p$retained_mapped / p$mapped)),
        tags$br(), tags$small(sprintf("Total database: %s sequences. %s unresolved; excluded from this estimate. Native engine behavior for unresolved sequences may differ.",
          fmt(p$total), fmt(p$unresolved))),
        if (p$overlapping_taxa > 0L) tags$div(tags$small(sprintf(
          "%d selected descendant clade(s) already covered by an ancestor; counted once.", p$overlapping_taxa))))
    }, error = function(e) tags$small(class = "text-danger", conditionMessage(e)))
  })
  output$taxonomy_annotation_status <- renderText({
    req(xml_current())
    row <- result_db()
    if (is.null(row)) return("No local annotation database associated with these results.")
    paste("Annotation database:", row$name)
  })

  # ---- Alignment XML cache and current result state ----
  .cache <- new.env(parent = emptyenv())
 
  xml_current <- reactiveVal(NULL)
  last_run_signature <- reactiveVal(NULL)
 
  
  current_run_signature <- reactive({
    list(
      aligner = input$aligner %||% "",
      program = input$program %||% "",
      db = input$db %||% "",
      evalue = input$eval %||% "",
      taxonomy_mode = input$taxonomy_search_mode %||% "none",
      taxonomy_ids = if (identical(input$taxonomy_search_mode %||% "none", "none")) "" else input$taxonomy_search_ids %||% ""
    )
  })
  
  # Clear stale results if user changes run-defining inputs before clicking Run.
  observeEvent(current_run_signature(), {
    sig <- current_run_signature()
    last <- last_run_signature()
    
    if (!is.null(last) && !identical(sig, last)) {
      result_search_scope(NULL)
      xml_current(NULL)
      logf("[RUN] Cleared stale alignment results after input change")
    }
  }, ignoreInit = TRUE)
  
  use_upload <- reactive({
    is.list(input$fasta) &&
      !is.null(input$fasta$datapath) &&
      nzchar(input$fasta$datapath) &&
      file.exists(input$fasta$datapath)
  })
  
  # ---- Keep DB builder backend compatible with molecule type ----
  observeEvent(input$make_type, {
    req(input$make_type)
    
    if (identical(input$make_type, "nucl")) {
      updateSelectInput(
        session,
        "make_backend",
        choices = c("BLAST" = "blast"),
        selected = "blast"
      )
    } else {
      selected <- input$make_backend
      valid_choices <- c("BLAST" = "blast", "DIAMOND" = "diamond")
      
      if (is.null(selected) || !(selected %in% unname(valid_choices))) {
        selected <- "blast"
      }
      
      updateSelectInput(
        session,
        "make_backend",
        choices = valid_choices,
        selected = selected
      )
    }
  }, ignoreInit = FALSE)
  
  # ---- Run alignment ----
  blastresults <- eventReactive(input$blast, {
#    cat("[debug] 1. ENTERED\n")

    aligner <- toupper(input$aligner %||% "BLAST")
#    cat("[debug] 2. aligner=", aligner, "\n")

    validate_alignment_inputs(input, use_upload = use_upload())
#    cat("[debug] 3. passed validate_alignment_inputs\n")

    prog <- match.arg(input$program, aligner_program_choices(aligner))
#    cat("[debug] 4. prog=", prog, "\n")

    evalue <- suppressWarnings(as.numeric(trimws(input$eval %||% "")))
#    cat("[debug] 5. evalue=", evalue, "\n")

    shiny::validate(
      shiny::need(
        is.finite(evalue) && evalue > 0,
        "Please provide a valid positive e-value, e.g. 1e-5, 0.001, or 1."
      )
    )
#    cat("[debug] 6. passed evalue validate\n")

    params <- collect_aligner_params(
      input = input,
      aligner = aligner,
      program = prog
    )
#    cat("[debug] 7. params collected:", paste(names(params), unlist(params), sep="=", collapse=", "), "\n")

    db_res <- resolve_db_selection(
      db_input = input$db,
      registry = db_registry(),
      program  = prog,
      aligner  = aligner
    )
#    cat("[debug] 8. db_res: path=", db_res$db_path, " backend=", db_res$backend, " remote=", db_res$remote, "\n")

    filter <- collect_taxonomy_search(db_res)
    params$taxonomy_filter <- filter

    logf("[RUN] aligner=%s program=%s db=%s evalue=%s", aligner, prog, input$db, evalue)
#    cat("[debug] 9. past logf\n")

    file_sig <- make_query_signature(input, use_upload = use_upload())
#    cat("[debug] 10. file_sig computed (len=", nchar(file_sig), ")\n")

    key <- digest::digest(list(aligner, prog, db_res$db_path, input$db, evalue, file_sig, params))
#    cat("[debug] 11. cache key=", key, "\n")

    if (exists(key, envir = .cache, inherits = FALSE)) {
      alignment_stage("Restoring cached alignment results")
#      cat("[debug] 12. CACHE HIT -- returning cached result\n")
      xml <- get(key, envir = .cache, inherits = FALSE)
      result_db(selected_annotation_db())
      result_search_scope(list(filter=filter))
      xml_current(xml)
      last_run_signature(current_run_signature())
      save_current_preferences(params)
      return(xml)
    }
#    cat("[debug] 12. cache miss, proceeding to run\n")

    tmp_fa <- materialize_query_fasta(input, use_upload = use_upload())
#    cat("[debug] 13. tmp_fa path=", tmp_fa$path, " exists=", file.exists(tmp_fa$path), "\n")
    on.exit(tmp_fa$cleanup(), add = TRUE)

#    cat("[debug] 14. ABOUT TO CALL run_aligner_as_xml\n")
    xml <- run_aligner_as_xml(
      aligner     = aligner,
      program     = prog,
      query_fasta = tmp_fa$path,
      db          = db_res$db_path,
      evalue      = evalue,
      remote      = db_res$remote,
      params      = params,
      progress    = alignment_stage
    )
#    cat("[debug] 15. run_aligner_as_xml RETURNED\n")

    logf("[RUN] XML returned for aligner=%s program=%s", aligner, prog)

    assign(key, xml, envir = .cache)

    result_db(selected_annotation_db())
    result_search_scope(list(filter=filter))
    xml_current(xml)
    last_run_signature(current_run_signature())
    save_current_preferences(params)

    xml
  }, ignoreNULL = TRUE)
 
  observeEvent(input$blast, {
    begin_alignment_operation("Running sequence search")
    tryCatch(invisible(blastresults()), error=operation_error)
  })
  
  # ---- Apply uploaded search strategy after dynamic UI updates ----
  observeEvent(
    list(input$aligner, input$aligner_preset, pending_strategy()),
    {
      # restore user parameters
      if (isTRUE(restoring_preferences())) {
        return(invisible(NULL))
      }
      
      strategy <- pending_strategy()
      req(!is.null(strategy))
      
      aligner <- toupper(strategy$aligner %||% "BLAST")
      
      req(identical(toupper(input$aligner %||% ""), aligner))
      
      preset <- strategy$preset %||% ""
      valid_presets <- preset_choices(aligner)
      
      if (nzchar(preset) && preset %in% valid_presets) {
        updateSelectInput(session, "aligner_preset", selected = preset)
      }
      
      if (nzchar(strategy$program %||% "")) {
        updateSelectInput(session, "program", selected = strategy$program)
      }
      
      if (nzchar(strategy$database %||% "")) {
        updateSelectInput(session, "db", selected = strategy$database)
      }
      
      if (nzchar(strategy$evalue %||% "")) {
        updateTextInput(session, "eval", value = as.character(strategy$evalue))
      }
      
      updateCheckboxInput(
        session,
        "show_advanced_params",
        value = isTRUE(strategy$show_advanced_params)
      )
      
      params <- strategy$parameters %||% list()
      restore_taxonomy_search(params, strategy$database, strategy$aligner)
      
      session$onFlushed(function() {
        session$onFlushed(function() {
          restored_param_values(params)
          pending_strategy(NULL)
          showNotification("Search strategy loaded.", type = "message")
        }, once = TRUE)
      }, once = TRUE)
      
    },
    ignoreInit = TRUE
  )
  
  # ---- Load alignment XML from file ----
  observeEvent(input$blast_xml, {
    req(
      is.list(input$blast_xml),
      nzchar(input$blast_xml$datapath),
      file.exists(input$blast_xml$datapath)
    )
    
    begin_alignment_operation("Loading alignment XML")
    xml <- tryCatch(localignr_read_alignment_xml(input$blast_xml$datapath, progress=alignment_stage),
      localignr_xml_error = function(e) {
        message("[XML] ", conditionMessage(e))
        shiny::showNotification(conditionMessage(e), type = "error", duration = NULL)
        NULL
      })
    if (is.null(xml)) return(invisible(NULL))
    result_db(if (isTRUE(input$xml_use_selected_db)) selected_annotation_db() else NULL)
    result_search_scope(NULL)
    last_run_signature(NULL)
    xml_current(xml)
  })
  
  # Cache document-local HSP pointers for repeated selections.
  alignment_index <- reactive({
    x <- xml_current()
    req(!is.null(x))
    alignment_work("Indexing query, hit and HSP records",function() localignr_alignment_index(x))
  })

   # ---- Parse alignment XML ----
  parsedresults <- reactive({
    x <- xml_current()
    req(!is.null(x))

    aligner <- toupper(input$aligner %||% "BLAST")

    out <- alignment_work("Extracting alignment results",function()
      parse_aligner_xml_to_df(x, aligner = aligner))

    logf("[ALIGNMENT][%s] Parsed %d rows", aligner, nrow(out))

    out
  })

  # ---- Results workspace selection (XML-local HSP ordinals) ----
  workspace_order <- reactive(localignr_workspace_order(alignment_index()))
  workspace_hit_order <- reactive(localignr_workspace_hit_order(alignment_index(),workspace_order()))
  workspace_anchor <- reactiveVal(NULL)
  workspace_proxy <- DT::dataTableProxy("alignmentResults", session=session)
  observeEvent(xml_current(), {
    workspace_anchor(NULL)
    if (is.null(xml_current())) return()
    alignment_stage("Preparing workspace selection")
    ranked <- workspace_order()
    if (length(ranked) && isolate(display_prefs())$auto_select) workspace_anchor(ranked[1L])
    shiny::updateTabsetPanel(session, "main_tabs", selected="Alignment results")
    shiny::updateTabsetPanel(session, "alignment_inspector", selected=isolate(display_prefs())$inspector)
  }, ignoreNULL=FALSE, priority=100)
  workspace_choose <- function(row, open=FALSE, sync=FALSE) {
    req(xml_current())
    if (!localignr_workspace_valid_row(row, nrow(alignment_index()$keys))) return(invisible(NULL))
    workspace_anchor(as.integer(row))
    query <- as.character(alignment_index()$keys$query_iteration[row])
    if (!is.null(input$overview_query) && !identical(input$overview_query,query))
      shiny::updateSelectInput(session,"overview_query",selected=query)
    if (sync) {
      rows <- input$alignmentResults_rows_all
      size <- input$alignmentResults_page_size
      page <- localignr_navigation_page(row,rows,size)
      if (!is.null(page) && !isTRUE(row %in% input$alignmentResults_rows_current)) DT::selectPage(workspace_proxy,page)
      DT::selectRows(workspace_proxy, as.integer(row))
    }
    if (open) shiny::updateTabsetPanel(session,"alignment_inspector",selected="pairwise")
  }
  observeEvent(input$alignmentResults_rows_selected, {
    if (!identical(as.integer(input$alignmentResults_rows_selected),workspace_anchor()))
      workspace_choose(input$alignmentResults_rows_selected,open=TRUE)
  }, ignoreNULL=TRUE)
  observeEvent(input$workspace_inspect, {
    workspace_choose(input$workspace_inspect, open=TRUE, sync=TRUE)
  })
  observeEvent(input$workspace_overview_hsp, {
    req(xml_current())
    row <- input$workspace_overview_hsp
    if (isTRUE(row %in% overview_data()$rows$xml_row)) workspace_choose(row, open=TRUE, sync=TRUE)
  })
  observeEvent(input$workspace_previous, {
    workspace_choose(localignr_workspace_step(alignment_index(),workspace_hit_order(),workspace_anchor(),-1L),open=TRUE,sync=TRUE)
  })
  observeEvent(input$workspace_next, {
    workspace_choose(localignr_workspace_step(alignment_index(),workspace_hit_order(),workspace_anchor(),1L),open=TRUE,sync=TRUE)
  })
  output$workspace_counts <- renderText({
    if (is.null(xml_current())) return("Run a search or load alignment XML to begin.")
    idx <- alignment_index(); k <- idx$keys
    sprintf("%s · %d queries with hits · %d hits · %d HSPs", toupper(idx$program),
      length(unique(k$query_iteration)), nrow(unique(k[c("query_iteration","hit_index")])), nrow(k))
  })

  # ---- Results table ----
  output$alignmentResults <- renderDT({
    display_revision()
    df <- parsedresults()

    meta <- subject_meta()
    render_table <- function() render_alignment_results_dt(df = df, subject_meta = meta,
                                workspace=list(preferences=display_prefs(), identity=localignr_workspace_identity(alignment_index()),
                                  span=localignr_workspace_span(alignment_index()),
                                  query_no=alignment_index()$keys$query_iteration,
                                  description=vapply(alignment_index()$hit,localignr_alignment_text,character(1),tag="Hit_def"),
                                  selected=isolate(workspace_anchor())))
    if (!is.null(active_alignment_operation) || nrow(df) >= 1000L)
      alignment_work("Preparing results table",render_table)
    else render_table()
  })
 
  # ---- Exploratory taxonomy summaries (never mutate parsedresults()) ----
  taxonomy_summary_rows <- reactive({
    req(xml_current())
    rows <- localignr_taxonomy_summary_rows(parsedresults(), subject_meta(), xml_current())
    shiny::validate(shiny::need("taxon_id" %in% names(rows), "No taxonomy annotations available for these results."))
    shiny::validate(shiny::need(nrow(rows) > 0L, "No returned alignments."))
    rows
  })
  output$taxonomy_summary_status <- renderUI({
    rows <- taxonomy_summary_rows()
    known <- !is.na(rows$taxon_id) & nzchar(rows$taxon_id)
    tags$p(sprintf("Resolved taxonomy: %d of %d HSPs. Distinct-taxa counts exclude unresolved TaxIDs.",
                   sum(known), nrow(rows)))
  })
  output$taxonomy_summary_query_ui <- renderUI({
    rows <- taxonomy_summary_rows()
    queries <- rows[!duplicated(rows$query_iteration), c("query_iteration", "query_ID"), drop = FALSE]
    labels <- paste0("Query ", queries$query_iteration, ": ", queries$query_ID)
    selectInput("taxonomy_summary_query", "Query (only queries with returned HSPs)",
                choices = c("All queries" = "all", stats::setNames(as.character(queries$query_iteration), labels)))
  })
  taxonomy_scoped_rows <- reactive({
    rows <- taxonomy_summary_rows()
    choice <- input$taxonomy_summary_query %||% "all"
    if (identical(choice, "all")) return(rows)
    rows[as.character(rows$query_iteration) == choice, , drop = FALSE]
  })
  # Treemap database context follows completed results, otherwise the live selection.
  treemap_db_row <- reactive({
    if (!is.null(xml_current())) result_db() else selected_annotation_db()
  })
  treemap_db_data <- reactive({
    row <- treemap_db_row()
    shiny::validate(shiny::need(!is.null(row) && isTRUE(row$has_taxonomy), "Select a taxonomy-aware local database."))
    tryCatch({
      alignment_work("Loading database taxonomy composition",function() {
      comp <- localignr_composition_connect(row$taxonomy_map_path, row$taxonomy_dir)
      on.exit(localignr_taxonomy_db_close(comp), add=TRUE)
      list(nodes=localignr_composition_get(comp), metadata=comp$metadata, name=row$name)
      })
    }, error=function(e) shiny::validate(shiny::need(FALSE, conditionMessage(e))))
  })
  treemap_comparison_data <- reactive({
    d <- treemap_db_data()
    scope <- if (!is.null(xml_current())) result_search_scope() else NULL
    filtered <- !is.null(scope) && !is.null(scope$filter)
    use_eligible <- filtered && identical(input$taxonomy_treemap_baseline %||% "eligible", "eligible")
    if (use_eligible) d$nodes <- localignr_treemap_eligible(d$nodes, scope$filter)
    d$eligible <- use_eligible
    d$filtered <- filtered
    d$unknown <- !is.null(xml_current()) && is.null(scope)
    d$filter <- if(filtered) scope$filter else NULL
    d
  })
  treemap_db_paths <- reactive(localignr_treemap_paths(treemap_comparison_data()$nodes))
  treemap_hit_data <- reactive({
    rows <- localignr_taxonomy_units(taxonomy_scoped_rows(), "subjects")
    ids <- as.character(rows$taxon_id)
    ids <- ids[!is.na(ids) & nzchar(ids)]
    shiny::validate(shiny::need(length(ids)>0L, "No taxonomically resolved alignment hits."))
    alignment_work("Computing hit taxonomy composition",function()
      list(nodes=localignr_composition_counts(ids,taxonomy_index_for(result_db())),
      mapped=length(ids), unresolved=nrow(rows)-length(ids)))
  })
  treemap_hit_paths <- reactive(localignr_treemap_paths(treemap_hit_data()$nodes))
  output$taxonomy_treemap_hit_status <- renderText({
    h <- treemap_hit_data()
    sprintf("%s unique mapped hits; %s unresolved hits excluded.",
      format(h$mapped,big.mark=","),format(h$unresolved,big.mark=","))
  })
  output$taxonomy_treemap_status <- renderUI({
    d <- treemap_comparison_data()
    fmt <- function(x) format(x,big.mark=",",scientific=FALSE,trim=TRUE)
    tags$div(
      tags$p(sprintf("%s: %s mapped of %s total sequences; %s unresolved excluded from tiles.",
        d$name, fmt(d$metadata$mapped_sequences), fmt(d$metadata$total_sequences), fmt(d$metadata$unresolved_sequences))),
      tags$p(if(d$eligible) sprintf("Eligible mapped baseline: %s sequences (%s TaxIDs: %s).",
        fmt(sum(d$nodes$direct_sequence_count)), d$filter$mode, paste(d$filter$ids,collapse=", "))
        else if(d$unknown) "Full database baseline: imported XML has unknown search-filter provenance."
        else if(d$filtered) "Full database baseline selected; search was taxonomy-filtered."
        else "Full database baseline; no recorded taxonomy filter."))
  })
  treemap_parent_choices <- reactive({
    n <- treemap_db_data()$nodes
    stats::setNames(n$taxid, sprintf("%s (%s; TaxID %s)",n$name,n$rank,n$taxid))
  })
  treemap_select_parent <- function(id) {
    choices <- treemap_parent_choices()
    updateSelectizeInput(session,"taxonomy_treemap_parent",choices=choices,
      selected=if(id %in% choices) id else "1",server=TRUE)
  }
  observeEvent({
    req(identical(input$main_tabs,"Taxonomy"))
    treemap_parent_choices()
  }, {
    treemap_select_parent(isolate(input$taxonomy_treemap_parent %||% "1"))
  })
  observeEvent(input$taxonomy_treemap_reset, treemap_select_parent("1"))
  treemap_tiles <- function(d,paths) {
    metric <- input$taxonomy_treemap_metric %||% "sequences"
    localignr_treemap_layout(localignr_treemap_groups(d$nodes,
      localignr_treemap_units(d$nodes,metric), input$taxonomy_treemap_parent %||% "1",
      input$taxonomy_treemap_outer %||% "class", input$taxonomy_treemap_inner %||% "none", paths))
  }
  treemap_db_tiles <- reactive({
    d <- treemap_comparison_data(); paths <- treemap_db_paths()
    alignment_work("Preparing database treemap",function() treemap_tiles(d,paths))
  })
  treemap_hit_tiles <- reactive({
    d <- treemap_hit_data(); paths <- treemap_hit_paths()
    alignment_work("Preparing alignment-hit treemap",function() treemap_tiles(d,paths))
  })
  output$taxonomy_treemap_db <- renderPlot(localignr_treemap_plot(treemap_db_tiles()))
  output$taxonomy_treemap_hits <- renderPlot(localignr_treemap_plot(treemap_hit_tiles()))
  treemap_detail <- function(tiles, point) {
    t <- localignr_treemap_at(tiles,point)
    if(is.null(t)) return("Hover over a tile to inspect it.")
    sprintf("%s%s | TaxID %s | %s units (%.2f%% of displayed units)",t$outer_name,
      if(nzchar(t$inner_name)) paste0(" / ",t$inner_name) else "",
      if(nzchar(t$inner)) t$inner else if(nzchar(t$outer)) t$outer else "unassigned",
      format(t$count,big.mark=","),100*t$count/sum(tiles$count))
  }
  output$taxonomy_treemap_db_detail <- renderText(treemap_detail(treemap_db_tiles(),input$taxonomy_treemap_db_hover))
  output$taxonomy_treemap_hits_detail <- renderText(treemap_detail(treemap_hit_tiles(),input$taxonomy_treemap_hits_hover))
  treemap_zoom <- function(tiles, point) {
    t <- localignr_treemap_at(tiles,point)
    if(is.null(t)) return()
    id <- if(nzchar(t$inner)) t$inner else t$outer
    if(nzchar(id) && id %in% treemap_db_data()$nodes$taxid)
      treemap_select_parent(id)
  }
  observeEvent(input$taxonomy_treemap_db_click,treemap_zoom(treemap_db_tiles(),input$taxonomy_treemap_db_click))
  observeEvent(input$taxonomy_treemap_hits_click,treemap_zoom(treemap_hit_tiles(),input$taxonomy_treemap_hits_click))
  taxonomy_rank_summary <- reactive({
    localignr_taxonomy_rank_summary(taxonomy_scoped_rows(), input$taxonomy_summary_rank %||% "class",
                                    taxonomy_tree_paths(), taxonomy_index_for(result_db()),
                                    input$taxonomy_summary_unit %||% "subjects")
  })
  output$taxonomy_summary_table <- renderDT({
    out <- taxonomy_rank_summary()
    out$percent <- round(out$percent, 2)
    DT::datatable(out[c("group", "label", "count", "percent")], rownames = FALSE, escape = TRUE,
                  colnames = c("TaxID", "Taxon", "Count", "%"), selection = "none")
  })
  output$taxonomy_summary_plot <- renderPlot({
    out <- taxonomy_rank_summary()
    shiny::validate(shiny::need(nrow(out) > 0L, "No countable taxa for this selection."))
    top <- input$taxonomy_summary_top %||% 15L
    req(is.finite(top))
    top <- max(1L, min(25L, as.integer(top)))
    out <- head(out, top)
    labels <- abbreviate(paste0(out$label, ifelse(out$group == "", "", paste0(" [", out$group, "]"))),
                         minlength = 34, strict = TRUE)
    old <- graphics::par(mar = c(4, 13, 2, 1)); on.exit(graphics::par(old))
    graphics::barplot(rev(out$count), names.arg = rev(labels), horiz = TRUE, las = 1,
                      col = "steelblue", border = NA, xlab = "Count", cex.names = 0.75)
  })
  taxonomy_tree_paths <- reactive({
    rows <- taxonomy_summary_rows()
    index <- taxonomy_index_for(result_db())
    req(!is.null(index))
    localignr_taxonomy_paths(rows$taxon_id, index)
  })
  output$taxonomy_tree_node_ui <- renderUI({
    paths <- taxonomy_tree_paths()
    index <- taxonomy_index_for(result_db())
    ids <- unique(c("1", unlist(paths, use.names = FALSE)))
    n <- localignr_taxonomy_get_nodes(ids, index)
    labels <- paste0(n$name, " [", n$rank, "; ", ids, "]")
    selectizeInput("taxonomy_tree_node", "Ancestral node", choices = stats::setNames(ids, labels),
                   selected = "1", options = list(maxOptions = 100))
  })
  taxonomy_tree_summary <- reactive({
    index <- taxonomy_index_for(result_db())
    req(!is.null(index))
    localignr_taxonomy_children_summary(taxonomy_scoped_rows(), taxonomy_tree_paths(),
      input$taxonomy_tree_node %||% "1", index, input$taxonomy_summary_unit %||% "subjects")
  })
  output$taxonomy_tree_plot <- renderPlot({
    out <- taxonomy_tree_summary()
    shiny::validate(shiny::need(nrow(out) > 0L, "No countable hits below this node."))
    index <- taxonomy_index_for(result_db())
    node <- input$taxonomy_tree_node %||% "1"
    parent <- localignr_taxonomy_get_nodes(node, index)$name
    shown <- head(out, 12L)
    y <- rev(seq_len(nrow(shown)))
    old <- graphics::par(mar = c(1, 1, 3, 1)); on.exit(graphics::par(old))
    graphics::plot.new()
    graphics::plot.window(xlim = c(0, 1), ylim = c(0, max(y) + 1))
    graphics::title(main = paste0("Immediate children (", nrow(shown), " of ", nrow(out), ")"))
    graphics::text(0.02, mean(y), labels = abbreviate(paste0(parent, " [", node, "]"), 22), adj = 0, cex = 0.8)
    graphics::segments(0.28, mean(y), 0.38, mean(y), col = "gray50")
    graphics::segments(0.38, min(y), 0.38, max(y), col = "gray50")
    graphics::segments(0.38, y, 0.48, y, col = "gray50")
    graphics::points(rep(0.48, length(y)), y, pch = 19, col = "steelblue")
    graphics::text(0.50, y, labels = paste0(abbreviate(shown$name, 27), " (", shown$count, ")"), adj = 0, cex = 0.8)
  })
  output$taxonomy_tree_table <- renderDT({
    out <- taxonomy_tree_summary()
    DT::datatable(out[c("node", "name", "rank", "count")], rownames = FALSE, escape = TRUE,
                  colnames = c("TaxID / category", "Child taxon", "Rank", "Count"), selection = "none")
  })
  output$taxonomy_subset_group_ui <- renderUI({
    rows <- taxonomy_scoped_rows()
    req(nrow(rows) > 0L)
    keys <- unique(localignr_taxonomy_group(rows, input$taxonomy_summary_rank %||% "class",
      taxonomy_tree_paths(), taxonomy_index_for(result_db())))
    labels <- localignr_taxonomy_group_labels(keys, taxonomy_index_for(result_db()))
    labels <- paste0(labels, ifelse(keys == "", "", paste0(" [", keys, "]")))
    ord <- order(labels); keys <- keys[ord]; labels <- labels[ord]
    selectInput("taxonomy_subset_group", "Rank group", choices = c("All groups" = "all",
      stats::setNames(paste0("group:", keys), labels)))
  })
  taxonomy_subset_rows <- reactive({
    rows <- taxonomy_scoped_rows()
    choice <- input$taxonomy_subset_group %||% "all"
    if (identical(choice, "all")) return(rows)
    keys <- localignr_taxonomy_group(rows, input$taxonomy_summary_rank %||% "class",
      taxonomy_tree_paths(), taxonomy_index_for(result_db()))
    rows[paste0("group:", keys) == choice, , drop = FALSE]
  })
  output$taxonomy_subset_table <- renderDT({
    rows <- taxonomy_subset_rows()
    cols <- intersect(c("xml_row", "query_iteration", "query_ID", "hit_ID", "bitscore", "eval", "taxon_id", "taxon_name",
                        paste0("taxon_", input$taxonomy_summary_rank %||% "class")), names(rows))
    DT::datatable(rows[cols], rownames = FALSE, escape = TRUE, selection = "single", filter = "top")
  })
  output$taxonomy_subset_alignment <- renderText({
    rows <- taxonomy_subset_rows()
    sel <- input$taxonomy_subset_table_rows_selected
    req(length(sel) == 1L, sel >= 1L, sel <= nrow(rows))
    render_alignment_for_row(xml_doc = xml_current(), row_index = rows$xml_row[sel], width = 40,
                             index = alignment_index())
  })
  output$download_taxonomy_summary <- downloadHandler(
    filename = function() "taxonomy_rank_summary.tsv",
    content = function(file) {
      out <- taxonomy_rank_summary()
      out$rank <- rep(input$taxonomy_summary_rank %||% "class", nrow(out))
      out$counting_unit <- rep(input$taxonomy_summary_unit %||% "subjects", nrow(out))
      out$query_scope <- rep(if (identical(input$taxonomy_summary_query %||% "all", "all")) "All queries" else
        paste0("Query ", input$taxonomy_summary_query, ": ", paste(unique(taxonomy_scoped_rows()$query_ID), collapse = "; ")), nrow(out))
      out$database <- rep(result_db()$name, nrow(out))
      out$taxonomy_snapshot <- rep(result_db()$taxonomy_snapshot, nrow(out))
      utils::write.table(out, file, sep = "\t", quote = TRUE, row.names = FALSE, na = "")
    })
  output$download_taxonomy_subset <- downloadHandler(
    filename = function() "taxonomy_matching_hsps.tsv",
    content = function(file) utils::write.table(taxonomy_subset_rows(), file, sep = "\t",
                                               quote = TRUE, row.names = FALSE, na = ""))

  # ---- Query-coordinate HSP overview (DT row indices are XML ordinals) ----
  overview_queries <- reactive(localignr_overview_queries(alignment_index()))
  output$overview_query_ui <- renderUI({
    q <- overview_queries()
    shiny::validate(shiny::need(nrow(q) > 0L, "No returned alignments."))
    label <- ifelse(is.na(q$label), "(unknown query)", q$label)
    labels <- paste0("Query ", q$query_iteration, ": ", ifelse(nchar(label)>70, paste0(substr(label,1,67),"…"),label))
    anchor <- isolate(workspace_anchor())
    selected <- if (localignr_workspace_valid_row(anchor,nrow(alignment_index()$keys))) as.character(alignment_index()$keys$query_iteration[anchor]) else as.character(q$query_iteration[1L])
    selectInput("overview_query", "Query", choices = stats::setNames(as.character(q$query_iteration), labels), selected=selected, selectize=FALSE)
  })
  overview_data <- reactive({
    q <- overview_queries()
    shiny::validate(shiny::need(nrow(q) > 0L, "No returned alignments."))
    choice <- match(input$overview_query %||% as.character(q$query_iteration[1L]), as.character(q$query_iteration))
    if (is.na(choice)) choice <- 1L
    L <- q$length[choice]
    shiny::validate(shiny::need(is.finite(L) && L >= 1 && L == floor(L), "Query length unavailable in XML."))
    # Default to the XML itself; DT filter synchronization is opt-in.
    filtered <- identical(input$overview_scope, "filtered")
    rows <- localignr_overview_scope_rows(alignment_index(), filtered,
      if (filtered) input$alignmentResults_rows_all else NULL)
    scheme <- input$overview_color %||% "identity"
    d <- localignr_overview_rows(alignment_index(), q$query_iteration[choice], rows,
      if (identical(scheme, "taxonomy")) subject_meta() else NULL)
    localignr_overview_prepare(d, L, input$overview_sort %||% "bitscore", input$overview_limit %||% 30L)
  })
  overview_view <- function(export=FALSE) {
    if (identical(input$overview_scope, "filtered") &&
        is.null(input$alignmentResults_rows_all)) {
      if (export) return(NULL)
      return(shiny::tags$p("No matching table rows reported (or table filters are not synchronized yet). Choose All returned hits to view the XML directly."))
    }
    model <- overview_data()
    program <- alignment_index()$program
    unit <- if (isTRUE(program %in% c("blastn", "blastx", "tblastx"))) "nt" else if (isTRUE(program %in% c("blastp", "tblastn"))) "aa" else "sequence positions"
    q <- overview_queries()
    i <- match(input$overview_query %||% as.character(q$query_iteration[1L]),as.character(q$query_iteration)); if(is.na(i)) i <- 1L
    localignr_overview_view(model, input$overview_color %||% "identity", unit,
      selected_row=workspace_anchor(), interactive=TRUE,
      export=export,export_title=paste("Query",q$query_iteration[i],q$label[i]))
  }
  output$alignment_overview <- renderUI(overview_view())
  output$overview_export_ui <- renderUI({
    localignr_graphic_export_controls("overview_graphic")
  })
  shiny::outputOptions(output, "overview_export_ui", suspendWhenHidden=FALSE)
  output$overview_graphic_download <- localignr_graphic_download(input,"overview_graphic",function() overview_view(TRUE),function() "LocAlignR-HSP-overview")

  # ---- Selected-hit architecture ----
  architecture_data <- reactive({
    req(xml_current())
    row <- workspace_anchor()
    req(localignr_workspace_valid_row(row,nrow(alignment_index()$keys)))
    localignr_architecture_model(alignment_index(),row)
  })
  architecture_view <- function(export=FALSE) {
    if (is.null(xml_current()) || is.null(workspace_anchor())) {
      if(export) return(NULL)
      return(tags$p(class="lar-hint","Select a result to inspect its alignment architecture."))
    }
    m <- architecture_data()
    if(!nrow(m$rows)) return(localignr_architecture_view(m,export=export))
    localignr_architecture_view(m,input$architecture_mode %||% "ribbons",
      input$architecture_color %||% "identity",export=export,emphasis=input$architecture_emphasis %||% "highlight")
  }
  output$alignment_architecture <- renderUI(architecture_view())
  output$architecture_export_ui <- renderUI({
    localignr_graphic_export_controls("architecture_graphic")
  })
  shiny::outputOptions(output, "architecture_export_ui", suspendWhenHidden=FALSE)
  output$architecture_graphic_download <- localignr_graphic_download(input,"architecture_graphic",function() architecture_view(TRUE),function() if(identical(input$architecture_mode,"dotplot")) "LocAlignR-HSP-dotplot" else "LocAlignR-alignment-architecture")
  observeEvent(input$workspace_architecture_hsp, {
    req(xml_current(),workspace_anchor())
    row <- input$workspace_architecture_hsp
    if (isTRUE(row %in% architecture_data()$rows$xml_row)) workspace_choose(row,open=TRUE,sync=TRUE)
  })

  # ---- Pairwise alignment viewer ----
  pairwise_anchor <- reactive({
    req(xml_current())
    sel <- workspace_anchor()
    req(localignr_workspace_valid_row(sel, nrow(alignment_index()$keys)))
    as.integer(sel)
  })
  output$pairwise_hsp_ui <- renderUI({
    anchor <- pairwise_anchor()
    idx <- alignment_index()
    rows <- localignr_pairwise_siblings(idx, anchor)
    choices <- setNames(paste(anchor, rows, sep=":"), paste("HSP", idx$keys$hsp_index[rows]))
    selectInput("pairwise_hsp", "HSP", choices, selected=paste(anchor,anchor,sep=":"))
  })
  pairwise_row <- reactive({
    anchor <- pairwise_anchor()
    rows <- localignr_pairwise_siblings(alignment_index(), anchor)
    values <- paste(anchor,rows,sep=":")
    choice <- match(input$pairwise_hsp %||% "",values)
    if (length(choice)==1L && !is.na(choice)) rows[choice] else anchor
  })
  observeEvent(input$pairwise_hsp, {
    row <- pairwise_row()
    if (!identical(row, pairwise_anchor())) workspace_choose(row,sync=TRUE)
  })
  pairwise_hsp <- reactive(localignr_alignment_hsp(alignment_index(), pairwise_row()))
  output$workspace_selected <- renderUI({
    if (is.null(xml_current()) || !nrow(alignment_index()$keys) || is.null(workspace_anchor())) return(tags$p(class="lar-hint", "Select a result row or HSP to inspect its alignment."))
    h <- pairwise_hsp(); rank <- localignr_workspace_hit_position(alignment_index(),workspace_hit_order(),pairwise_row())
    tags$div(class="lar-selected",
      tags$strong(paste("Subject:",h$subject_id)),
      tags$div(class="lar-hint", paste0("Query ", h$key$query_iteration, " · Hit ", h$key$hit_index,
        " · HSP ", h$key$hsp_index, " · Navigation: ",rank," of ",length(workspace_hit_order())," returned hits (best HSP score order)")),
      tags$div(class="lar-query-description", title=h$query_id, paste("Query:",h$query_id)))
  })
  output$workspace_metrics <- renderUI({
    localignr_workspace_metrics(pairwise_hsp())
  })
  output$pairwise_scheme_ui <- renderUI({
    display_revision()
    choices <- localignr_pairwise_schemes(alignment_index()$program)
    selected <- display_prefs()$scheme
    selectInput("pairwise_scheme", "Color scheme", choices, selected=if(selected %in% choices) selected else "match")
  })
  shiny::outputOptions(output, "pairwise_scheme_ui", suspendWhenHidden=FALSE)
  output$clicked <- renderTable({
    row <- parsedresults()[pairwise_row(), , drop=FALSE]
    details <- render_clicked_summary_table(row=row, subject_meta=subject_meta())
    plain <- details$Field!="Hit ID"
    details$Value[plain] <- as.character(htmltools::htmlEscape(details$Value[plain]))
    details
  }, rownames=FALSE, colnames=FALSE, sanitize.text.function=function(x) x)
  output$alignment <- renderText({
    localignr_pairwise_text(pairwise_hsp(), input$pairwise_width %||% 40L)
  })
  output$pairwise_view <- renderUI({
    localignr_pairwise_view(pairwise_hsp(), input$pairwise_scheme %||% "match",
                           input$pairwise_width %||% 40L, input$pairwise_font %||% 13L)
  })
  output$pairwise_download <- downloadHandler(
    filename=function() "LocAlignR-pairwise-alignment.html",
    content=function(file) {
      hsp <- pairwise_hsp()
      htmltools::save_html(htmltools::tags$div(
        htmltools::tags$h2("LocAlignR pairwise alignment"),
        htmltools::tags$p(paste("Query:",hsp$query_id)),
        htmltools::tags$p(paste("Subject:",hsp$subject_id)),
        localignr_pairwise_view(hsp,input$pairwise_scheme %||% "match",
                              input$pairwise_width %||% 40L,input$pairwise_font %||% 13L)),file=file)
    })

  # ---- Selected HSP and full-table data exports ----
  output$pairwise_text_download <- downloadHandler(
    filename=function() "LocAlignR-selected-HSP.txt",
    content=function(file) writeLines(localignr_hsp_plain_text(pairwise_hsp(), input$pairwise_width %||% 40L), file, useBytes=TRUE))
  output$pairwise_aligned_fasta <- downloadHandler(
    filename=function() "LocAlignR-aligned-HSP.fasta",
    content=function(file) writeLines(localignr_hsp_fasta(pairwise_hsp()), file, useBytes=TRUE))
  output$pairwise_ungapped_fasta <- downloadHandler(
    filename=function() "LocAlignR-ungapped-HSP.fasta",
    content=function(file) writeLines(localignr_hsp_fasta(pairwise_hsp(), ungapped=TRUE), file, useBytes=TRUE))
  export_results_data <- reactive({
    req(xml_current())
    localignr_export_results(parsedresults(), alignment_index(), subject_meta())
  })
  output$download_results_csv <- downloadHandler(
    filename=function() "LocAlignR-results.csv",
    content=function(file) localignr_with_operation("Exporting CSV",function(update) {
      update("Preparing results data")
      data <- export_results_data()
      update("Writing CSV file")
      localignr_write_delimited(data,file,sep=",")
    },session))
  output$download_results_tsv <- downloadHandler(
    filename=function() "LocAlignR-results.tsv",
    content=function(file) localignr_with_operation("Exporting TSV",function(update) {
      update("Preparing results data")
      data <- export_results_data()
      update("Writing TSV file")
      localignr_write_delimited(data,file,sep="\t")
    },session))

  # ---- Enhanced standalone report (legacy report remains available) ----
  observeEvent(input$configure_html_report, {
    showModal(modalDialog(title="Export HTML report",
      radioButtons("report_scope", "Report scope", c("Selected HSP"="hsp", "Selected hit"="hit", "Query of selected hit"="query", "Filtered results"="filtered", "Complete search"="all"), selected="query"),
      checkboxGroupInput("report_sections", "Include in report", localignr_report_sections(), selected=unname(localignr_report_sections())),
      tags$p(class="lar-hint", "All scoped HSPs are included in the results table if selected. Figures are limited to 20 queries and 40 hits; pairwise views to 100 HSPs or 100,000 alignment columns. The report labels these limits."),
      footer=tagList(modalButton("Close"),downloadButton("download_enhanced_report","Download HTML report")),easyClose=TRUE))
  })
  output$download_enhanced_report <- downloadHandler(
    filename=function() paste0("LocAlignR-report-",format(Sys.time(),"%Y%m%d_%H%M%S"),".html"),
    content=function(file) {
      tryCatch(localignr_with_operation("Generating HTML report",function(update) {
        req(xml_current())
        update("Preparing report inputs")
        localignr_write_enhanced_report(file,xml_current(),parsedresults(),subject_meta(),alignment_index(),
          scope=input$report_scope %||% "query", selected=workspace_anchor(), filtered=input$alignmentResults_rows_all,
          sections=input$report_sections %||% character(), overview_color=input$overview_color %||% "identity",
          overview_sort=input$overview_sort %||% "bitscore",overview_limit=input$overview_limit %||% 30L,
          architecture_color=input$architecture_color %||% "identity",scheme=input$pairwise_scheme %||% "match",
          width=input$pairwise_width %||% 40L,font=input$pairwise_font %||% 13L,
          annotation_database=if(is.null(result_db())) NULL else result_db()$name,progress=update)
      },session), error=function(e) { shiny::showNotification(conditionMessage(e),type="error"); stop(e) })
    })

  # ---- Download HTML report ----
  output$download_report <- downloadHandler(
    filename = function() {
      paste0("align_report_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".html")
    },
    content = function(file) {
      op <- localignr_operation_progress("Generating legacy HTML report",session)
      on.exit(op$close(),add=TRUE)
      op$update("Preparing report data")
      x <- isolate(xml_current())
      shiny::validate(shiny::need(!is.null(x), "Load or run alignment first."))

      df <- isolate(parsedresults())
      shiny::validate(shiny::need(nrow(df) > 0, "No results to export."))

      op$update("Writing report file")

      build_and_save_html_report(
        file         = file,
        xml_doc      = x,
        df           = df,
        subject_meta = subject_meta()
      )
    }
  )

 
  # ---- Download raw alignment XML ----
  output$download_xml <- downloadHandler(
    filename = function() {
      paste0("align_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".xml")
    },
    content = function(file) {
      doc <- isolate(xml_current())
      shiny::validate(shiny::need(!is.null(doc), "No alignment XML available"))
      saveXML(doc, file = file)
    }
  )
 
 
  # ---- Download search strategy JSON ----
  output$download_strategy <- downloadHandler(
    filename = function() {
      paste0("localignr_search_strategy_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".json")
    },
    content = function(file) {
      aligner <- toupper(input$aligner %||% "BLAST")
      program <- input$program %||% NULL

      params <- collect_aligner_params(
        input = input,
        aligner = aligner,
        program = program
      )

      if (!identical(input$taxonomy_search_mode %||% "none", "none")) {
        params$taxonomy_filter <- collect_taxonomy_search(resolve_db_selection(
          input$db, db_registry(), program, aligner))
      }
      # Do not export machine-specific taxonomy paths.
      if (!is.null(params$taxonomy_filter)) params$taxonomy_filter$directory <- NULL
      strategy <- build_search_strategy(
        input = input,
        params = params
      )

      write_search_strategy(strategy, file)
    }
  ) 
 
  # ---- Download job report ----
  output$download_job_report <- downloadHandler(

    filename = function() {
      paste0(
        "localignr_job_",
        format(Sys.time(), "%Y%m%d_%H%M%S"),
        ".yml"
      )
    },

    content = function(file) {

      req(xml_current())

      op <- localignr_operation_progress("Generating job report",session)
      on.exit(op$close(),add=TRUE)
      op$update("Preparing reproducibility metadata")

      params <- collect_aligner_params(
        input,
        aligner = toupper(input$aligner),
        program = input$program
      )

      if (!identical(input$taxonomy_search_mode %||% "none", "none")) {
        params$taxonomy_filter <- collect_taxonomy_search(resolve_db_selection(
          input$db, db_registry(), input$program, toupper(input$aligner)))
      }
      reg <- db_registry()

      db_row <- reg[
        reg$name == input$db,
        ,
        drop = FALSE
      ]

      report <- build_job_report(
        input = input,
        registry_entry = if (nrow(db_row))
          as.list(db_row[1, ])
        else list(),
        results_df = parsedresults(),
        params = params
      )

      yaml::write_yaml(report, file)
    }
  ) 

  # ---- Download Excel spreadsheet ----
  output$download_xlsx <- downloadHandler(
    filename = function() {
      paste0("align_results_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".xlsx")
    },
    content = function(file) {
      op <- localignr_operation_progress("Exporting Excel spreadsheet",session)
      on.exit(op$close(),add=TRUE)
      op$update("Preparing report data")
      x <- isolate(xml_current())
      shiny::validate(shiny::need(!is.null(x), "Load or run alignment first."))

      df <- isolate(parsedresults())
      shiny::validate(shiny::need(nrow(df) > 0, "No results to export."))

      op$update("Writing report file")

      build_and_save_alignment_xlsx_report(
        file         = file,
        xml_doc      = x,
        df           = df,
        subject_meta = subject_meta()
      )
    }
  )

  # ---- Build local sequence DB ----
  make_log <- reactiveVal("")
  
  append_make_log <- function(...) {
    msg <- sprintf(...)
    old <- make_log()
    make_log(paste0(old, if (nzchar(old)) "\n" else "", msg))
  }
  
  output$make_log <- renderText(make_log())
  
  # ---- Output-directory chooser for DB building ----
  make_dir_roots <- build_shinyfiles_volumes()
  
  shinyFiles::shinyDirChoose(
    input = input,
    id = "make_outdir_browse",
    roots = make_dir_roots,
    session = session,
    allowDirCreate = TRUE
  )
  
  observeEvent(input$make_outdir_browse, {
    sel <- tryCatch(
      shinyFiles::parseDirPath(make_dir_roots, input$make_outdir_browse),
      error = function(e) character(0)
    )
    
    if (length(sel) == 1 && !is.na(sel) && nzchar(sel)) {
      updateTextInput(
        session = session,
        inputId = "make_outdir",
        value = normalizePath(sel, winslash = "/", mustWork = FALSE)
      )
    }
  }, ignoreInit = TRUE)
  
  observeEvent(input$make_run, {
    make_log("")
    tryCatch(localignr_with_operation("Building local sequence database",function(update) {
      update("Validating inputs and preparing database")
      update("Checking taxonomy resources and build parameters")
      taxonomy <- localignr_taxonomy_build_input(input)
      if (!is.null(taxonomy)) {
        append_make_log("[taxonomy] Assignment method: %s", taxonomy$method)
        append_make_log("[taxonomy] Checking shared NCBI resources; first use may require downloads.")
      }
      run_makeseqdb_and_register(
        input = input,
        cfg = cfg,
        db_registry = db_registry,
        allowed_db_fun = function(program) allowed_db_choices(program, aligner = "BLAST"),
        session = session,
        append_log = append_make_log,
        taxonomy = taxonomy, progress=update
      )
      update("Refreshing database registry and metadata cache")
      rm(list = ls(envir = metadata_cache), envir = metadata_cache)
      logf("[META] Metadata cache cleared after DB registration")
    },session), error = function(e) {
      msg <- conditionMessage(e)
      if (!nzchar(msg)) msg <- "Database construction failed. Check inputs and build log."
      append_make_log("[error] %s", msg)
      showNotification(msg, type = "error", duration = 10)
    })
  })
  
  # ---- Load search strategy from JSON ----
  observeEvent(input$upload_strategy, {
    req(
      is.list(input$upload_strategy),
      nzchar(input$upload_strategy$datapath),
      file.exists(input$upload_strategy$datapath)
    )
    
    strategy <- tryCatch(
      read_search_strategy(input$upload_strategy$datapath),
      error = function(e) {
        showNotification(
          paste("Could not load search strategy:", e$message),
          type = "error"
        )
        NULL
      }
    )
    
    req(!is.null(strategy))
    
    pending_strategy(strategy)
    
    updateSelectInput(
      session,
      "aligner",
      selected = toupper(strategy$aligner %||% "BLAST")
    )
  })
}
