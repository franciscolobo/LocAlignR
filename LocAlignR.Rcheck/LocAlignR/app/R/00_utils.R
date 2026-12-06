# R/00_utils.R

`%||%` <- function(a, b) if (!is.null(a)) a else b

logf <- function(...) message(sprintf(...))

build_shinyfiles_volumes <- function() {
  c(
    Home = normalizePath("~", winslash = "/", mustWork = TRUE),
    `Working Dir` = normalizePath(getwd(), winslash = "/", mustWork = TRUE),
    shinyFiles::getVolumes()()
  )
}


#' Run an external command with indeterminate progress and elapsed time.
#' The child process runs independently, but this R call polls synchronously.
#' BLAST/DIAMOND XML mode does not expose a reliable completion percentage.
#'
#' Stdout/stderr are captured to files rather than pipes to avoid a pipe-
#' buffer deadlock on large XML output (a real risk once alignment stdout
#' exceeds the OS pipe buffer, ~64KB on Linux, if nothing drains it while the
#' process is still writing).
#'
#' @param command Path to the executable.
#' @param args Character vector of arguments.
#' @param timeout_sec Hard timeout; process is killed if exceeded.
#' @param progress_text Label shown above the progress bar.
#' @param poll_interval Seconds between polls/UI updates.
#' @param tau Deprecated, retained for compatibility; no effect.
#' @param progress Optional stage/count/detail callback.
#' @param stdout_file Optional path to capture stdout into (defaults to a
#'   tempfile). Use this when the aligner itself doesn't write output via
#'   its own `-out`/`--out` flag.
#'
#' @param env Optional child-process environment (NULL inherits the parent).
#' @return list(status, stdout, stderr, timed_out), shaped like the relevant
#'   fields of processx::run()'s result.
run_process_with_progress <- function(
    command,
    args,
    timeout_sec,
    progress_text = "Running...",
    poll_interval = 0.4,
    tau = NULL,
    stdout_file = NULL,
    env = NULL,
    progress = NULL
) {

  owns_stdout <- is.null(stdout_file)
  stdout_file <- stdout_file %||% tempfile(pattern = "stdout_", fileext = ".log")
  stderr_file <- tempfile(pattern = "stderr_", fileext = ".log")

  proc <- NULL
  on.exit({
    if (!is.null(proc) && proc$is_alive()) {
      proc$kill()
      proc$wait(timeout = 1000L)
    }
    unlink(stderr_file)
    if (owns_stdout) unlink(stdout_file)
  }, add = TRUE)

  proc <- processx::process$new(
    command = command,
    args = args,
    stdout = stdout_file,
    stderr = stderr_file,
    env = env,
    cleanup = TRUE
  )

  if (is.null(progress)) {
    operation <- localignr_operation_progress(progress_text)
    on.exit(operation$close(), add = TRUE)
    progress <- operation$update
  }
  localignr_progress_emit(progress, progress_text)

  start_time <- Sys.time()
  timed_out <- FALSE

  repeat {
    elapsed <- as.numeric(difftime(Sys.time(), start_time, units = "secs"))

    if (!proc$is_alive()) break

    if (elapsed >= timeout_sec) {
      proc$kill()
      timed_out <- TRUE
      break
    }

    localignr_progress_emit(progress, progress_text,
      detail=sprintf('%d seconds elapsed', round(elapsed)))

    Sys.sleep(poll_interval)
  }

  localignr_progress_emit(progress, "Collecting process output")

  status <- if (timed_out) NA_integer_ else proc$get_exit_status()

  read_log <- function(path) {
    if (file.exists(path)) paste(readLines(path, warn = FALSE), collapse = "\n") else ""
  }

  list(
    status    = status,
    stdout    = read_log(stdout_file),
    stderr    = read_log(stderr_file),
    timed_out = timed_out
  )
}
