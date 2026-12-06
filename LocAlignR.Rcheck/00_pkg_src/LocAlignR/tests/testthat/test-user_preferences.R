test_that("build_current_preferences captures fields with correct defaults", {
  mock_input <- list(aligner = "BLAST", program = "blastp", db = "nr")

  prefs <- build_current_preferences(mock_input, params = list(threads = 2L))

  expect_equal(prefs$aligner, "BLAST")
  expect_equal(prefs$evalue, "1e-5")   # default when input$eval is absent
  expect_false(prefs$show_advanced_params)
  expect_equal(prefs$parameters$threads, 2L)
})

test_that("display defaults keep taxonomy ranks hidden and normalize invalid values", {
  p <- localignr_normalize_display(NULL)
  expect_true("hit_ID" %in% p$columns)
  expect_true("taxon_name" %in% p$columns)
  expect_false(any(paste0("taxon_",c("id","phylum","class","genus","species")) %in% p$columns))
  expect_equal(p$page_size,10L)
  expect_equal(localignr_normalize_display(list(width=999, font=NA_real_, scheme="bad", page_size=12, bars="yes")),p)
  q <- localignr_normalize_display(list(columns=c("taxon_genus","unknown"), auto_select=FALSE, bars=FALSE))
  expect_equal(q$columns,c("hit_ID","taxon_genus"))
  expect_false(q$auto_select)
  expect_false(q$bars)
  expect_equal(localignr_normalize_display(list(columns=character()))$columns,"hit_ID")
})

test_that("display preferences persist without overwriting search preferences", {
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
})
