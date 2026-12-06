test_that("missing taxonomy manifests fail closed without warnings", {
  directory <- tempfile("missing-manifest-")
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  expect_warning(expect_false(localignr_taxonomy_validate(directory)), NA)
})

test_that("treemap tile areas preserve represented weights", {
  weights <- c(1, 2, 7)
  tiles <- localignr_treemap_rects(weights)
  areas <- (tiles[, "xmax"] - tiles[, "xmin"]) *
    (tiles[, "ymax"] - tiles[, "ymin"])
  expect_equal(unname(areas), weights / sum(weights))
  expect_equal(sum(areas), 1)
})

test_that("Shiny validation calls have explicit namespaces", {
  app <- dirname(.app_r_dir)
  paths <- c(file.path(app, "server.R"), file.path(app, "ui.R"),
             list.files(.app_r_dir, pattern = "\\.R$", full.names = TRUE),
             list.files(file.path(app, "ui"), pattern = "\\.R$", full.names = TRUE))
  for (path in paths) {
    tokens <- utils::getParseData(parse(path, keep.source = TRUE))
    calls <- tokens[tokens$token == "SYMBOL_FUNCTION_CALL" &
                      tokens$text %in% c("validate", "need"), , drop = FALSE]
    for (i in seq_len(nrow(calls))) {
      line <- readLines(path, warn = FALSE)[calls$line1[i]]
      prefix <- substr(line, 1L, calls$col1[i] - 1L)
      expect_match(prefix, "shiny::[[:space:]]*$", info = path)
    }
  }
})

test_that("process runner preserves caller-owned stdout and returns captured logs", {
  executable <- file.path(R.home("bin"), "Rscript")
  skip_if_not(file.exists(executable))
  path <- tempfile("caller-stdout-")
  on.exit(unlink(path))
  result <- run_process_with_progress(executable,
    c("--vanilla", "-e", "cat('stdout-marker'); cat('stderr-marker', file=stderr())"),
    timeout_sec = 30, stdout_file = path, progress = function(...) NULL)
  expect_equal(result$status, 0L)
  expect_match(result$stdout, "stdout-marker")
  expect_match(result$stderr, "stderr-marker")
  expect_true(file.exists(path))
})
