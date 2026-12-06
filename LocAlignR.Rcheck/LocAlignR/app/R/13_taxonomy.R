# Shared NCBI taxonomy snapshots. No side effects when sourced.
localignr_taxonomy_root <- function() {
  file.path(tools::R_user_dir('LocAlignR', 'data'), 'taxonomy')
}

localignr_taxonomy_specs <- function() {
  list(
    list(url = 'https://ftp.ncbi.nih.gov/pub/taxonomy/taxdump.tar.gz',
         files = c('nodes.dmp', 'names.dmp', 'merged.dmp', 'delnodes.dmp')),
    list(url = 'https://ftp.ncbi.nih.gov/blast/db/taxdb.tar.gz',
         files = c('taxdb.btd', 'taxdb.bti', 'taxonomy4blast.sqlite3'))
  )
}

localignr_taxonomy_sha256 <- function(path) {
  digest::digest(file = path, algo = 'sha256', serialize = FALSE)
}

# Download over verified HTTPS, using the OS curl on macOS/Windows when available.
# Callers still verify the expected archive checksum before extraction.
localignr_download_https <- function(url, dest, timeout = 1200, quiet = FALSE) {
  if (length(url) != 1L || is.na(url) || !startsWith(url, "https://"))
    stop("Expected an HTTPS download URL", call. = FALSE)
  if (file.exists(dest)) stop("Download destination already exists: ", dest)
  partial <- tempfile(".download-", tmpdir = dirname(dest))
  on.exit(unlink(partial), add = TRUE)
  os <- Sys.info()[["sysname"]]
  native <- if (identical(os, "Darwin")) "/usr/bin/curl" else if (identical(os, "Windows")) {
    file.path(Sys.getenv("SystemRoot", "C:/Windows"), "System32", "curl.exe")
  } else ""
  errors <- character()
  if (!quiet) message("Downloading ", url)
  if (nzchar(native) && file.exists(native)) {
    if (!quiet) message("Using system curl: ", native)
    result <- tryCatch(processx::run(native, c(
      "-q", "--fail", "--location", "--silent", "--show-error",
      "--proto", "=https", "--proto-redir", "=https",
      "--connect-timeout", "30", "--max-time", as.character(timeout),
      "--output", partial, "--", url
    ), timeout = timeout + 30, error_on_status = FALSE), error = identity)
    if (!inherits(result, "error") && result$status == 0L &&
        file.exists(partial) && isTRUE(file.info(partial)$size > 0)) {
      if (!file.rename(partial, dest)) stop("Cannot publish download: ", dest)
      return(invisible(dest))
    }
    errors <- c(errors, if (inherits(result, "error")) conditionMessage(result) else result$stderr)
    unlink(partial)
    if (!quiet) message("System curl failed; trying R/libcurl")
  }
  old <- options(timeout = max(timeout, getOption("timeout", 60)))
  on.exit(options(old), add = TRUE)
  result <- tryCatch(utils::download.file(url, partial, mode = "wb",
                                         method = "libcurl", quiet = quiet), error = identity)
  if (inherits(result, "error") || !isTRUE(result == 0L) ||
      !file.exists(partial) || !isTRUE(file.info(partial)$size > 0)) {
    errors <- c(errors, if (inherits(result, "error")) conditionMessage(result) else "R/libcurl download failed")
    stop("HTTPS download failed: ", url, "\n", paste(errors, collapse = "\n"), call. = FALSE)
  }
  if (!file.rename(partial, dest)) stop("Cannot publish download: ", dest)
  invisible(dest)
}

# A snapshot is valid only if every expected resource matches its recorded hash.
localignr_taxonomy_validate <- function(directory) {
  tryCatch({
    manifest <- file.path(directory, 'manifest.json')
    if (!file.exists(manifest) || dir.exists(manifest)) return(FALSE)
    m <- jsonlite::read_json(manifest)
    expected <- unlist(lapply(localignr_taxonomy_specs(), `[[`, 'files'), use.names = FALSE)
    hashes <- unlist(m$files, use.names = TRUE)
    if (!identical(sort(names(hashes)), sort(expected))) return(FALSE)
    paths <- file.path(directory, expected)
    if (!all(file.exists(paths)) || any(dir.exists(paths))) return(FALSE)
    identical(unname(hashes[expected]), vapply(paths, localignr_taxonomy_sha256, '', USE.NAMES = FALSE))
  }, error = function(e) FALSE)
}

# Downloads are staged under the same filesystem and never replace a valid snapshot.
# A refresh creates a new snapshot; existing databases can retain their original one.
localignr_taxonomy_ensure <- function(root = localignr_taxonomy_root(), refresh = FALSE, progress=NULL) {
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  root <- normalizePath(root, winslash = '/', mustWork = TRUE)
  candidates <- list.dirs(root, recursive = FALSE, full.names = TRUE)
  candidates <- sort(candidates[grepl('^ncbi-[0-9]{8}T[0-9]{6}Z-[a-f0-9]{16}$', basename(candidates))], decreasing = TRUE)
  if (is.function(progress)) progress("Checking local taxonomy resources")
  if (!refresh) for (p in candidates) {
    if (localignr_taxonomy_validate(p)) {
      if (is.function(progress)) progress("Checking taxonomy database index")
      localignr_taxonomy_db_build(p)
      return(p)
    }
  }
  stage <- tempfile('.taxonomy-stage-', tmpdir = root)
  if (!dir.create(stage)) stop('Cannot create taxonomy staging directory')
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  old <- options(timeout = max(600, getOption('timeout', 60)))
  on.exit(options(old), add = TRUE)
  specs <- localignr_taxonomy_specs()
  archives <- list()
  for (s in specs) {
    if (is.function(progress)) progress("Downloading taxonomy resource",detail=basename(s$url))
    archive <- file.path(stage, basename(s$url))
    localignr_download_https(s$url, archive, timeout = 1200)
    checksum_path <- paste0(archive, '.md5')
    localignr_download_https(paste0(s$url, '.md5'), checksum_path, timeout = 120, quiet = TRUE)
    line <- trimws(readLines(checksum_path, warn = FALSE)[1L])
    expected_md5 <- sub('^([a-fA-F0-9]{32}).*$', '\\1', line)
    if (!grepl('^[a-fA-F0-9]{32}$', expected_md5) || !identical(tolower(expected_md5), unname(tools::md5sum(archive)))) {
      stop('Taxonomy archive checksum mismatch: ', s$url)
    }
    if (is.function(progress)) progress("Verifying and extracting taxonomy resource",detail=basename(s$url))
    members <- utils::untar(archive, list = TRUE, tar = 'internal')
    selected <- vapply(s$files, function(f) {
      matches <- members[members %in% c(f, paste0('./', f))]
      if (length(matches) != 1L) stop('Missing or ambiguous archive member: ', f)
      matches
    }, '')
    utils::untar(archive, files = unname(selected), exdir = stage, tar = 'internal')
    paths <- file.path(stage, s$files)
    if (!all(file.exists(paths)) || any(dir.exists(paths))) stop('Incomplete taxonomy extraction')
    if (any(file.info(paths[!s$files %in% c('merged.dmp', 'delnodes.dmp')])$size <= 0)) stop('Empty taxonomy resource')
    archives[[basename(s$url)]] <- list(url = s$url, md5 = tolower(expected_md5), sha256 = localignr_taxonomy_sha256(archive))
    unlink(c(archive, checksum_path))
  }
  files <- unlist(lapply(specs, `[[`, 'files'), use.names = FALSE)
  if (is.function(progress)) progress("Validating taxonomy snapshot")
  hashes <- setNames(vapply(file.path(stage, files), localignr_taxonomy_sha256, '', USE.NAMES = FALSE), files)
  timestamp <- format(Sys.time(), '%Y%m%dT%H%M%SZ', tz = 'UTC')
  fingerprint <- digest::digest(hashes, algo = 'sha256')
  destination <- file.path(root, paste0('ncbi-', timestamp, '-', substr(fingerprint, 1L, 16L)))
  jsonlite::write_json(list(provider = 'NCBI', downloaded_utc = timestamp, archives = archives, files = as.list(hashes)),
                       file.path(stage, 'manifest.json'), auto_unbox = TRUE, pretty = TRUE)
  if (!localignr_taxonomy_validate(stage)) stop('Staged taxonomy validation failed')
  if (dir.exists(destination) && localignr_taxonomy_validate(destination)) {
    localignr_taxonomy_db_build(destination)
    return(destination)
  }
  if (is.function(progress)) progress("Building shared taxonomy database")
  localignr_taxonomy_db_build(stage)
  if (!file.rename(stage, destination)) stop('Could not publish taxonomy snapshot')
  destination
}
