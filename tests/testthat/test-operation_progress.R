test_that("operation notifications are updated in place and removed once", {
  events <- list(); removed <- character()
  notify <- function(ui, id, duration, closeButton, session) {
    events[[length(events)+1L]] <<- list(html=as.character(ui),id=id,duration=duration)
    if (is.null(id)) "operation-1" else id
  }
  remove <- function(id,session) removed <<- c(removed,id)
  op <- localignr_operation_progress("Report",session=list(),notify=notify,remove=remove)
  op$update("Preparing")
  op$update("Rendering",2L,5L)
  expect_null(events[[1L]]$id)
  expect_identical(events[[2L]]$id,"operation-1")
  expect_match(events[[2L]]$html,"2 of 5 completed",fixed=TRUE)
  expect_false(grepl('value=',events[[1L]]$html,fixed=TRUE))
  expect_match(events[[2L]]$html,'value="2"',fixed=TRUE)
  op$close(); op$close(); op$update("Ignored")
  expect_identical(removed,"operation-1")
  expect_length(events,2L)
})

test_that("callbacks and operation wrappers also work without a Shiny session", {
  seen <- NULL
  localignr_progress_emit(function(stage,completed,total,detail) seen <<- list(stage,completed,total,detail),"Stage",1L,2L,"detail")
  expect_identical(seen,list("Stage",1L,2L,"detail"))
  expect_null(localignr_progress_emit(NULL,"Ignored"))
  expect_identical(localignr_with_operation("Test",function(update) {update("Work"); 42L},session=NULL),42L)
  expect_error(localignr_with_operation("Test",function(update) stop("failure"),session=NULL),"failure")
})
