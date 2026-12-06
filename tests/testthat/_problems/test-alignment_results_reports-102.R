# Extracted from test-alignment_results_reports.R:102

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "LocAlignR", path = "..")
attach(test_env, warn.conflicts = FALSE)

# test -------------------------------------------------------------------------
skip_if_not_installed("DT")
df <- data.frame(
    query_ID       = "Q1",
    hit_ID         = "H1",
    hsp_q_begin    = "1",
    hsp_q_end      = "50",
    hsp_h_begin    = "500",
    hsp_h_end      = "549",
    hit_length     = "50",
    query_fraction = "0.5",
    bitscore       = "77",
    eval           = "3.7e-158",
    stringsAsFactors = FALSE
  )
widget <- render_alignment_results_dt(df = df, subject_meta = empty_subject_meta())
