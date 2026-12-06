# Optional callbacks keep computational helpers independent of Shiny.
localignr_progress_emit <- function(callback, stage, completed=NULL, total=NULL, detail=NULL) {
  if (is.function(callback)) callback(stage, completed, total, detail)
  invisible(NULL)
}

# Each operation owns its notification, so nested work cannot remove another
# operation's indicator. No estimated percentages for uncountable work.
localignr_operation_progress <- function(title, session=shiny::getDefaultReactiveDomain(),
    notify=shiny::showNotification, remove=shiny::removeNotification) {
  id <- NULL
  closed <- FALSE
  update <- function(stage, completed=NULL, total=NULL, detail=NULL) {
    if (closed || is.null(session)) return(invisible(NULL))
    counted <- length(completed)==1L && length(total)==1L &&
      is.finite(completed) && is.finite(total) && total>0 && completed>=0 && completed<=total
    t <- shiny::tags
    bar <- if (counted) t$progress(value=completed,max=total,style='width:100%') else t$progress(style='width:100%')
    id <<- notify(t$div(role='status',`aria-live`='polite',
      t$strong(title),t$div(stage),bar,
      if(counted) t$div(sprintf('%s of %s completed',completed,total)),
      if(!is.null(detail)) t$small(detail)),
      id=id,duration=NULL,closeButton=FALSE,session=session)
    invisible(NULL)
  }
  close <- function() {
    if (!closed && !is.null(id)) remove(id,session=session)
    closed <<- TRUE
    invisible(NULL)
  }
  list(update=update,close=close)
}

localignr_with_operation <- function(title, work, session=shiny::getDefaultReactiveDomain()) {
  op <- localignr_operation_progress(title,session)
  on.exit(op$close(),add=TRUE)
  op$update('Preparing…')
  work(op$update)
}
