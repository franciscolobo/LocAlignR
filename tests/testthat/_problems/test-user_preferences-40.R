# Extracted from test-user_preferences.R:40

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "LocAlignR", path = "..")
attach(test_env, warn.conflicts = FALSE)

# test -------------------------------------------------------------------------
path <- file.path(tempfile("display-prefs-"),"prefs.yml")
on.exit(unlink(dirname(path),recursive=TRUE),add=TRUE)
search <- list(aligner="DIAMOND", program="blastp", parameters=list(threads=4L))
save_user_preferences(search,path)
display <- localignr_normalize_display(list(page_size=25L, columns=c("hit_ID","taxon_family"), scheme="clustal"))
localignr_update_preferences(list(display=display),path)
expect_equal(load_user_preferences(path)$parameters,search$parameters)
expect_equal(localignr_normalize_display(load_user_preferences(path)$display),display)
localignr_update_preferences(list(program="blastx"),path)
expect_equal(localignr_normalize_display(load_user_preferences(path)$display),display)
expect_equal(load_user_preferences(path)$program,"blastx")
localignr_update_preferences(list(display=localignr_display_defaults()),path)
expect_equal(load_user_preferences(path)$program,"blastx")
expect_equal(localignr_normalize_display(load_user_preferences(path)$display),localignr_display_defaults())
