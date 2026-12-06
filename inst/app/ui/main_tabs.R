# app/ui/main_tabs.R

source("ui/diagnostics_tab.R", local = FALSE)
source("ui/databases_tab.R", local = FALSE)

main_tabs <- function() {
  tabsetPanel(
    id = "main_tabs",

    tabPanel(
      "Alignment results",
      h4("Results"),
      textOutput("taxonomy_annotation_status"),
      uiOutput("taxonomy_columns_ui"),
      DTOutput("alignmentResults"),
      hr(),
      h4("Pairwise alignment"),
      p("Select a result row to inspect its alignment."),
      fluidRow(column(6, uiOutput("pairwise_hsp_ui")), column(6, uiOutput("pairwise_scheme_ui"))),
      fluidRow(column(6, sliderInput("pairwise_width", "Columns per block", min=20, max=120, value=40, step=10)),
               column(6, sliderInput("pairwise_font", "Font size (px)", min=10, max=22, value=13))),
      tableOutput("clicked"),
      uiOutput("pairwise_view"),
      downloadButton("pairwise_download", "Download selected alignment (HTML)"),
      tags$details(tags$summary("Plain text (select and copy)"), verbatimTextOutput("alignment"))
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
    diagnostics_tab
  )
}
