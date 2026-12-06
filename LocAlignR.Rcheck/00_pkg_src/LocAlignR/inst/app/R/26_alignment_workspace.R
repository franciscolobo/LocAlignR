# Workspace navigation uses XML ordinals, never accession or visible row position.
localignr_workspace_order <- function(index) {
  scores <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_bit-score")
  evalues <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_evalue")
  scores[!is.finite(scores)] <- -Inf
  evalues[!is.finite(evalues) | evalues < 0] <- Inf
  order(-scores, evalues, seq_along(scores))
}

localignr_workspace_valid_row <- function(row, n) {
  is.numeric(row) && length(row)==1L && is.finite(row) && row==floor(row) && row>=1 && row<=n
}

# Navigation is hit-level, ordered by each hit's best HSP. A selected
# secondary HSP still belongs to the same hit, including repeated accessions.
localignr_workspace_hit_order <- function(index, order=localignr_workspace_order(index)) {
  k <- index$keys[order,c("query_iteration","hit_index"),drop=FALSE]
  order[!duplicated(k)]
}

localignr_workspace_hit_position <- function(index, order, row) {
  if (!localignr_workspace_valid_row(row,nrow(index$keys))) return(NA_integer_)
  k <- index$keys
  which(k$query_iteration[order]==k$query_iteration[row] & k$hit_index[order]==k$hit_index[row])[1L]
}

localignr_workspace_step <- function(index, order, row, direction) {
  if (!length(order)) return(integer())
  pos <- localignr_workspace_hit_position(index,order,row)
  if (is.na(pos)) return(order[1L])
  order[max(1L,min(length(order),pos+direction))]
}

localignr_workspace_identity <- function(index) {
  n <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_align-len")
  id <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_identity")
  ifelse(is.finite(n) & n>0 & is.finite(id) & id>=0 & id<=n, 100*id/n, NA_real_)
}

# Exact HSP query span (native units), not union coverage across a hit.
localignr_workspace_span <- function(index) {
  a <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_query-from")
  b <- vapply(index$nodes, localignr_alignment_number, numeric(1), tag="Hsp_query-to")
  n <- vapply(index$query, localignr_alignment_number, numeric(1), tag="Iteration_query-len")
  valid <- is.finite(a) & is.finite(b) & is.finite(n) & n>0 & pmin(a,b)>=1 & pmax(a,b)<=n
  ifelse(valid,100*(abs(b-a)+1)/n,NA_real_)
}

localignr_workspace_metrics <- function(hsp) {
  t <- htmltools::tags
  fmt <- function(x) if (length(x)!=1L || !is.finite(x)) "—" else format(x, trim=TRUE, scientific=FALSE)
  pct <- function(x,n) if (length(x)!=1L || length(n)!=1L || !is.finite(x) || !is.finite(n) || n<=0) "—" else sprintf("%.1f%%",100*x/n)
  metric <- function(label,value) t$div(class="lar-metric", t$span(class="lar-metric-label",label),t$strong(value))
  cov <- if (is.finite(hsp$q_from) && is.finite(hsp$q_to) && is.finite(hsp$query_length) && hsp$query_length>0 && min(hsp$q_from,hsp$q_to)>=1 && max(hsp$q_from,hsp$q_to)<=hsp$query_length) (abs(hsp$q_to-hsp$q_from)+1)/hsp$query_length else NA_real_
  t$div(class="lar-metrics",
    metric("Identity",pct(hsp$identity,hsp$alignment_length)), metric("Query span",pct(cov,1)),
    metric("Positives",pct(hsp$positives,hsp$alignment_length)), metric("Gaps",pct(hsp$gaps,hsp$alignment_length)),
    metric("Bit score",fmt(hsp$bitscore)), metric("E-value",if(is.finite(hsp$evalue)) formatC(hsp$evalue,format="e",digits=2) else "—"),
    t$div(class="lar-coordinates", paste0("Query ",fmt(hsp$q_from),"–",fmt(hsp$q_to),"  |  Subject ",fmt(hsp$h_from),"–",fmt(hsp$h_to))))
}
