# Installed-package smoke test: real application graphic exporter, no Shiny server.
local({
  root <- system.file(package = "LocAlignR", mustWork = TRUE)
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "app", "R", "30_alignment_graphic_export.R"), envir = env)
  stopifnot(all(c("svg", "pdf", "png") %in% unname(env$localignr_graphic_formats())))
  svg <- env$localignr_graphic_svg(
    '<line x1="10" y1="10" x2="200" y2="100" stroke="black"/>',
    height = 120, title = "LocAlignR graphic smoke test")
  folder <- tempfile("localignr-graphics-")
  dir.create(folder)
  tryCatch({
    for (format in c("svg", "pdf", "png")) {
      path <- file.path(folder, paste0("test.", format))
      env$localignr_write_graphic(svg, path, format, width_in = 1, dpi = 150)
      stopifnot(file.exists(path), file.info(path)$size > 0)
      if (format == "pdf") stopifnot(identical(readBin(path, "raw", 5L), charToRaw("%PDF-")))
      if (format == "png") {
        bitmap <- png::readPNG(path)
        stopifnot(dim(bitmap)[2L] == 150L)
      }
      if (format == "svg") stopifnot(grepl("LocAlignR graphic smoke test", paste(readLines(path, warn = FALSE), collapse = " "), fixed = TRUE))
    }
    message("PASS: installed SVG, PDF and PNG graphic exports")
  }, finally = unlink(folder, recursive = TRUE))
})
