# Inclusive native-coordinate windows. No allocation proportional to sequence length.
localignr_navigation_range <- function(L, start=1, end=L) {
  if (length(L)!=1L || !is.finite(L) || L<1 || L!=floor(L)) return(NULL)
  if (length(start)!=1L || length(end)!=1L || !is.finite(start) || !is.finite(end) ||
      start!=floor(start) || end!=floor(end) || start<1 || end>L || start>end) return(NULL)
  c(as.numeric(start),as.numeric(end))
}
# Focus on an inclusive HSP span, with 10% flanking context on each side.
# Keep at least one native position of context where the sequence permits it.
localignr_navigation_focus <- function(L, from, to) {
  if (length(from)!=1L || length(to)!=1L || !is.finite(from) || !is.finite(to)) return(NULL)
  r <- localignr_navigation_range(L, min(from,to), max(from,to))
  if (is.null(r)) return(NULL)
  pad <- max(1, ceiling((diff(r)+1)*0.10))
  c(max(1,r[1]-pad), min(L,r[2]+pad))
}
localignr_navigation_ticks <- function(r) {
  n <- diff(r)+1; z <- sort(unique(c(r,pretty(r,n=5))))
  z[z>=r[1] & z<=r[2] & z==floor(z) & (z %in% r | (z>r[1]+.06*n & z<r[2]-.06*n))]
}
localignr_navigation_page <- function(row, rows, page_size) {
  if(length(row)!=1L || length(page_size)!=1L || !is.finite(page_size) || page_size<1) return(NULL)
  i <- match(row,rows); if(is.na(i)) return(NULL)
  as.integer(floor((i-1)/page_size)+1)
}
localignr_navigation_column <- function(hsp, side, position) {
  if(length(side)!=1L || length(position)!=1L || !is.finite(position) || position!=floor(position) || position<1 || !side %in% c('query','subject')) return(NULL)
  m <- tryCatch(localignr_alignment_columns(hsp$qseq,hsp$mid,hsp$hseq,hsp$q_from,hsp$q_to,hsp$h_from,hsp$h_to,hsp$program,hsp$q_frame,hsp$h_frame),error=function(e) NULL)
  if(is.null(m)) return(NULL)
  a <- m$columns[[paste0(side,'_start')]]; b <- m$columns[[paste0(side,'_end')]]
  i <- which(!is.na(a) & !is.na(b) & pmin(a,b)<=position & pmax(a,b)>=position)
  if(length(i)) i[1L] else NULL
}
# The domain contains a stable document/query/HSP key, full lengths, and optional
# focus windows. Architecture uses one controller for both axes, atomically.
localignr_focus_controller <- function(input, output, session, prefix, domain) {
  id <- function(s) paste0(prefix,'_',s)
  state <- shiny::reactiveVal(NULL)
  shiny::observe({
    old <- state()
    if (is.null(old)) return()
    d <- domain()
    if (!identical(old$key,d$key) || is.null(d$focus)) state(NULL)
  }, priority=50)
  current <- shiny::reactive({
    d <- domain(); old <- state()
    if (!is.null(old) && identical(old$key,d$key) && !is.null(d$focus)) d$focus else d$full
  })
  focus_selected <- function() {
    d <- domain()
    if (is.null(d$focus)) {
      shiny::showNotification('Select an HSP visible in this view before focusing.',type='message')
      return()
    }
    state(list(key=d$key))
  }
  # Preserve the existing controller events for tests and callers.
  shiny::observeEvent(input[[id('focus')]], focus_selected(),ignoreInit=TRUE)
  shiny::observeEvent(input[[id('full')]], state(NULL),ignoreInit=TRUE)
  shiny::observeEvent(input[[id('toggle')]], {
    if (!is.null(state())) state(NULL) else focus_selected()
  },ignoreInit=TRUE)
  shiny::observe({
    shiny::updateActionButton(session,id('toggle'),
      label=if(is.null(state())) 'Focus' else 'Full view')
  })
  output[[id('status')]] <- shiny::renderText({
    d <- domain(); windows <- current()
    fmt <- function(r) paste(format(r,scientific=FALSE,trim=TRUE),collapse='–')
    if (identical(windows,d$full)) return('')
    paste('Focused:',paste(paste(names(windows),vapply(windows,fmt,character(1))),collapse=' · '))
  })
  current
}
