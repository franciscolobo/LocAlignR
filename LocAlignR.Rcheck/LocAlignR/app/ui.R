# app/ui.R

library(shiny)
library(shinythemes)
library(DT)
library(shinyFiles)

source("ui/head.R", local = FALSE)
source("ui/panel_run_aligner.R", local = FALSE)
source("ui/panel_load_xml.R", local = FALSE)
source("ui/panel_build_db.R", local = FALSE)
source("ui/diagnostics_tab.R", local = FALSE)
source("ui/databases_tab.R", local = FALSE)
source("ui/main_tabs.R", local = FALSE)

options(shiny.maxRequestSize = 2048^3)  # allow large FASTA uploads

ui <- fluidPage(
  theme = shinytheme("cerulean"),
  localign_head(),
  
  tags$div(class="lar-global-header",
    tags$button(type="button", id="lar-focus-results", class="btn btn-default btn-sm lar-sidebar-toggle",
      title="Hide sidebar", `aria-label`="Hide sidebar", `aria-expanded`="true",
      `aria-controls`="lar-global-sidebar",
      htmltools::tag("svg", list(xmlns="http://www.w3.org/2000/svg", viewBox="0 0 24 24", width="22", height="22",
        fill="none", stroke="currentColor", `stroke-width`="1.7", `stroke-linecap`="round",
        `stroke-linejoin`="round", `aria-hidden`="true", focusable="false",
        htmltools::tag("rect", list(x="3", y="4", width="18", height="16", rx="2")),
        htmltools::tag("line", list(x1="9", y1="4", x2="9", y2="20")),
        htmltools::tag("path", list(class="lar-sidebar-close-icon", d="M16 9 L13 12 L16 15")),
        htmltools::tag("path", list(class="lar-sidebar-open-icon", d="M13 9 L16 12 L13 15"))))),
    titlePanel("LocAlignR")),
  
  sidebarLayout(
    sidebarPanel(
      width = 4,
      tags$div(id="lar-global-sidebar",
      div(
        class = "panel-group",
        id = "taskAccordion",
        panel_run_aligner(),
        panel_load_xml(),
        panel_build_db()
      ))
    ),
    
    mainPanel(
      width = 8,
      main_tabs()
    )
  )
)
