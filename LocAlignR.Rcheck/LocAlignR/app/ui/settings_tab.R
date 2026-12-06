localignr_settings_tab <- function() {
  tabPanel("Settings",
    tags$div(class="lar-preferences",
      h3("Settings"),
      p("Set defaults for results and alignment visualization. Quick controls in the results workspace apply only to the current session. Save settings to apply them now and remember them for future sessions."),
      uiOutput("display_preferences_ui"),
      tags$div(class="lar-actions",
        actionButton("display_save", "Save and apply settings", class="btn-primary"),
        actionButton("display_reset", "Restore defaults", class="btn-default")),
      textOutput("display_preferences_status")))
}
