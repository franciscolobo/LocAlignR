# app/ui/main_tabs.R

source("ui/diagnostics_tab.R", local = FALSE)
source("ui/databases_tab.R", local = FALSE)
source("ui/settings_tab.R", local = FALSE)

main_tabs <- function() {
  tabsetPanel(
    id = "main_tabs",

    tabPanel(
      "Alignment results",
      tags$div(id="localignr-results-workspace", class="lar-workspace",
        tags$div(class="lar-workspace-header",
          tags$div(h4("Search results"), textOutput("workspace_counts", inline=TRUE)),
          tags$div(class="lar-actions",
            tags$button(type="button", id="lar-focus-results", class="btn btn-default btn-sm",
              `aria-pressed`="false", "Expand workspace"),
            tags$button(type="button", id="lar-max-inspector", class="btn btn-default btn-sm",
              `aria-pressed`="false", "Maximize inspector"))),
        tags$div(id="lar-results-split", class="lar-split",
          tags$section(id="lar-results-table-pane", class="lar-table-pane", `aria-label`="Search results table",
            tags$p(class="lar-hint", "Select a row or click View to inspect an HSP. Each row represents one HSP."),
            textOutput("taxonomy_annotation_status"),
            DTOutput("alignmentResults")),
          tags$div(id="lar-results-divider", class="lar-divider", role="separator", tabindex="0",
            `aria-label`="Resize results and inspector", `aria-orientation`="horizontal",
            `aria-controls`="lar-results-table-pane lar-inspector-pane", `aria-valuemin`="0", `aria-valuemax`="100", `aria-valuenow`="40",
            tags$span()),
          tags$section(id="lar-inspector-pane", class="lar-inspector-pane", `aria-label`="Alignment inspector",
            tags$div(class="lar-inspector-heading", h4("Alignment inspector"),
              tags$div(class="lar-actions",
                actionButton("workspace_previous", "Previous hit", class="btn-default btn-sm"),
                actionButton("workspace_next", "Next hit", class="btn-default btn-sm"))),
            uiOutput("workspace_selected"),
            tabsetPanel(id="alignment_inspector", selected="pairwise",
              tabPanel("Pairwise alignment", value="pairwise",
                tags$div(class="lar-inspector-toolbar",
                  uiOutput("pairwise_hsp_ui"), uiOutput("pairwise_scheme_ui"),
                  tags$details(class="lar-settings", tags$summary("Display settings"),
                    sliderInput("pairwise_width", "Columns per block", min=20, max=120, value=40, step=10),
                    sliderInput("pairwise_font", "Font size (px)", min=10, max=22, value=13)),
                  downloadButton("pairwise_download", "Download HTML", class="btn-sm")),
                uiOutput("workspace_metrics"),
                uiOutput("pairwise_view"),
                tags$details(class="lar-settings", tags$summary("Full alignment details"), tableOutput("clicked")),
                tags$details(class="lar-settings", tags$summary("Plain text (select and copy)"), verbatimTextOutput("alignment"))),
              tabPanel("HSP overview", value="overview",
                tags$p(class="lar-hint", "Click a segment to inspect its pairwise alignment. Overview scope can be independent of table filters."),
                tags$div(class="lar-inspector-toolbar lar-overview-toolbar",
                  uiOutput("overview_query_ui"),
                  selectInput("overview_scope", "Display scope", c("All returned hits"="all", "Follow results-table filters"="filtered"), selected="all"),
                  selectInput("overview_color", "Color by", c("Identity"="identity", "Bit score"="bitscore", "E-value"="evalue", "Taxonomic phylum"="taxonomy")),
                  tags$details(class="lar-settings", tags$summary("Display settings"),
                    selectInput("overview_sort", "Rank hits by", c("Best bit score"="bitscore", "Lowest E-value"="evalue", "Highest HSP identity"="identity", "Union query coverage"="coverage")),
                    sliderInput("overview_limit", "Maximum displayed hits", min=10, max=100, value=30, step=10))),
                uiOutput("alignment_overview")))))
      )
    ),

    tabPanel(
      "Taxonomy",
      h4("Taxonomic treemaps"),
      p("Compare observed database and hit composition. The reference taxonomy is used internally only."),
      uiOutput("taxonomy_treemap_status"),
      uiOutput("taxonomy_summary_query_ui"),
      selectizeInput("taxonomy_treemap_parent", "Explore clade", choices=NULL),
      fluidRow(
        column(4, selectInput("taxonomy_treemap_outer", "Parent rank",
          choices = c("Immediate children"="child", "Domain"="domain", "Superkingdom"="superkingdom", "Kingdom"="kingdom", "Phylum"="phylum", "Class"="class", "Order"="order", "Family"="family", "Genus"="genus", "Species"="species"), selected="class")),
        column(4, selectInput("taxonomy_treemap_inner", "Nested rank",
          choices = c("None"="none", "Phylum"="phylum", "Class"="class", "Order"="order", "Family"="family", "Genus"="genus", "Species"="species"), selected="none")),
        column(4, selectInput("taxonomy_treemap_metric", "Tile area",
          choices = c("Unique sequences"="sequences", "Represented species-ranked nodes"="species", "Observed terminal nodes"="tips")))
      ),
      actionButton("taxonomy_treemap_reset", "Return to root"),
      radioButtons("taxonomy_treemap_baseline", "Database comparison baseline",
        choices=c("Eligible mapped sequences (recorded search filter)"="eligible", "Full database"="full"),
        selected="eligible", inline=TRUE),
      h5("Sequence database"),
      plotOutput("taxonomy_treemap_db", height="380px", hover=hoverOpts("taxonomy_treemap_db_hover", delay=150), click="taxonomy_treemap_db_click"),
      textOutput("taxonomy_treemap_db_detail"),
      h5("Alignment hits"),
      textOutput("taxonomy_treemap_hit_status"),
      plotOutput("taxonomy_treemap_hits", height="380px", hover=hoverOpts("taxonomy_treemap_hits_hover", delay=150), click="taxonomy_treemap_hits_click"),
      textOutput("taxonomy_treemap_hits_detail"),
      p("Hover over a tile for its count and TaxID; click a named tile to explore that clade. Hit counts follow the query selector above. Unresolved assignments are excluded from tiles."),
      hr(),
      h4("Taxonomic composition of returned alignments"),
      p("Summaries describe returned hits, not database composition or organism abundance."),
      uiOutput("taxonomy_summary_status"),
      fluidRow(
        column(6, selectInput("taxonomy_summary_rank", "Taxonomic rank",
          choices = c("Scientific name" = "name", "Domain" = "domain",
            "Superkingdom" = "superkingdom", "Kingdom" = "kingdom", "Phylum" = "phylum",
            "Class" = "class", "Order" = "order", "Family" = "family",
            "Genus" = "genus", "Species" = "species"), selected = "class")),
        column(6, selectInput("taxonomy_summary_unit", "Counting unit",
          choices = c("Unique subjects" = "subjects", "HSPs" = "hsps",
            "Distinct identified taxa (TaxIDs)" = "taxa")))
      ),
      numericInput("taxonomy_summary_top", "Maximum groups in plot", 15, min = 1, max = 25, step = 1),
      plotOutput("taxonomy_summary_plot", height = "420px"),
      downloadButton("download_taxonomy_summary", "Download rank summary (TSV)"),
      DTOutput("taxonomy_summary_table"),
      hr(),
      h4("Alignment-hit taxonomy hierarchy"),
      p("Select an ancestral node to inspect counts for its immediate children."),
      uiOutput("taxonomy_tree_node_ui"),
      plotOutput("taxonomy_tree_plot", height = "360px"),
      DTOutput("taxonomy_tree_table"),
      hr(),
      h4("Explore alignment subset"),
      p("This view does not change the original alignment results or their reports. TSV export includes all HSPs matching the query and rank-group selectors, regardless of table search filters."),
      uiOutput("taxonomy_subset_group_ui"),
      downloadButton("download_taxonomy_subset", "Download matching HSPs (TSV)"),
      DTOutput("taxonomy_subset_table"),
      verbatimTextOutput("taxonomy_subset_alignment")
    ),

    tabPanel(
      "Build DB log",
      h4("DB build log"),
      verbatimTextOutput("make_log")
    ),

    databases_tab,
    localignr_settings_tab(),
    diagnostics_tab
  )
}
