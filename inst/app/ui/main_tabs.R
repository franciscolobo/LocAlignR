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
      p("Alignment:", tableOutput("clicked")),
      verbatimTextOutput("alignment")
    ),

    tabPanel(
      "Taxonomy",
      h4("Taxonomic composition of returned alignments"),
      p("Summaries describe returned hits, not database composition or organism abundance."),
      uiOutput("taxonomy_summary_status"),
      uiOutput("taxonomy_summary_query_ui"),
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
      h4("NCBI taxonomy hierarchy"),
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
