# Treemaps of observed data only. A unit is assigned to exactly one tile.
localignr_treemap_units <- function(nodes, metric) {
  weight <- switch(metric, sequences = nodes$direct_sequence_count,
    species = as.numeric(nodes$rank == 'species'),
    tips = as.numeric(!nodes$taxid %in% nodes$parent_taxid[nodes$taxid != nodes$parent_taxid]),
    stop('Unknown treemap metric.'))
  data.frame(taxid=nodes$taxid, weight=weight, stringsAsFactors=FALSE)
}

# Paths in the observed hierarchy, with the self-parented root terminated.
localignr_treemap_paths <- function(nodes) {
  parent <- match(nodes$parent_taxid, nodes$taxid)
  if (anyNA(parent) || anyDuplicated(nodes$taxid)) stop('Invalid observed hierarchy.')
  parent[nodes$taxid == '1'] <- NA_integer_
  paths <- lapply(seq_len(nrow(nodes)), function(i) {
    p <- integer()
    while (!is.na(i)) {
      if (i %in% p) stop('Cycle in observed hierarchy.')
      p <- c(p,i); i <- parent[i]
    }
    rev(p)
  })
  stats::setNames(paths, nodes$taxid)
}

# Closest matching rank below the selected parent. Missing ranks are explicit;
# the nested rank must occur below its outer rank, never above it.
localignr_treemap_groups <- function(nodes, units, parent='1', outer='class', inner='species',
                                      paths=localignr_treemap_paths(nodes)) {
  units <- units[is.finite(units$weight) & units$weight > 0, , drop=FALSE]
  pos <- match(parent, nodes$taxid)
  empty <- data.frame(outer=character(),inner=character(),count=numeric(),
    outer_name=character(),inner_name=character())
  if (is.na(pos) || !nrow(units)) return(empty)
  choose <- function(p, rank) {
    if (rank == 'child') return(if(length(p)) p[1L] else NA_integer_)
    if (rank == 'none') return(NA_integer_)
    h <- p[nodes$rank[p] == rank]
    if(length(h)) tail(h,1L) else NA_integer_
  }
  groups <- vapply(units$taxid, function(id) {
    path <- paths[[as.character(id)]]
    at <- match(pos,path)
    if (is.na(at)) return(c(NA_integer_, NA_integer_, 0L))
    below <- if (at < length(path)) path[seq.int(at+1L,length(path))] else integer()
    a <- choose(below,outer)
    rest <- if (is.na(a)) below else below[seq_along(below)>match(a,below)]
    b <- choose(rest,inner)
    c(a,b,1L)
  }, integer(3L))
  keep <- groups[3L,] == 1L
  if (!any(keep)) return(empty)
  outer_ids <- nodes$taxid[groups[1L,keep]]
  inner_ids <- nodes$taxid[groups[2L,keep]]
  outer_ids[is.na(outer_ids)] <- ''
  inner_ids[is.na(inner_ids)] <- ''
  out <- stats::aggregate(count ~ outer + inner,
    data.frame(outer=outer_ids,inner=inner_ids,count=units$weight[keep]), sum)
  out$outer_name <- nodes$name[match(out$outer,nodes$taxid)]
  out$inner_name <- nodes$name[match(out$inner,nodes$taxid)]
  out$outer_name[out$outer==''] <- '(Unassigned at parent rank)'
  out$inner_name[out$inner==''] <- if(inner=='none') '' else '(Unassigned at nested rank)'
  out
}

# Binary partition, proportional to count. No extra plotting dependency.
localignr_treemap_rects <- function(weights, box=c(0,0,1,1)) {
  stopifnot(all(is.finite(weights)),all(weights>0))
  out <- matrix(NA_real_,length(weights),4L,dimnames=list(NULL,c('xmin','ymin','xmax','ymax')))
  split_box <- function(i,b) {
    if(length(i)==1L) {out[i,] <<- b; return(invisible(NULL))}
    w <- weights[i]; k <- which.min(abs(cumsum(w)[-length(w)]-sum(w)/2))
    f <- sum(w[seq_len(k)])/sum(w); a <- b; z <- b
    if(b[3]-b[1] >= b[4]-b[2]) {a[3] <- z[1] <- b[1]+f*(b[3]-b[1])}
    else {a[4] <- z[2] <- b[2]+f*(b[4]-b[2])}
    split_box(i[seq_len(k)],a); split_box(i[seq.int(k+1L,length(i))],z)
  }
  if(length(weights)) split_box(order(-weights,seq_along(weights)),box)
  out
}

localignr_treemap_layout <- function(groups) {
  if(!nrow(groups)) return(cbind(groups,localignr_treemap_rects(numeric())))
  outer <- stats::aggregate(count~outer,groups,sum)
  boxes <- localignr_treemap_rects(outer$count)
  rects <- matrix(NA_real_,nrow(groups),4L,dimnames=list(NULL,colnames(boxes)))
  by_outer <- split(seq_len(nrow(groups)), match(groups$outer,outer$outer))
  for(i in seq_len(nrow(outer))) {
    j <- by_outer[[as.character(i)]]
    rects[j,] <- localignr_treemap_rects(groups$count[j],boxes[i,])
  }
  cbind(groups,rects)
}

localignr_treemap_color <- function(id) {
  if(!nzchar(id)) return('#999999')
  # Stable across panels, independent of frequency and ordering.
  h <- sum(utf8ToInt(id)*seq_along(utf8ToInt(id))*137) %% 360
  grDevices::hcl(h,55,58)
}

localignr_treemap_plot <- function(tiles) {
  graphics::par(mar=c(0,0,0,0),xaxs='i',yaxs='i')
  graphics::plot.new(); graphics::plot.window(c(0,1),c(0,1))
  if(!nrow(tiles)) {graphics::text(.5,.5,'No represented units in this clade'); return(invisible(NULL))}
  graphics::rect(tiles$xmin,tiles$ymin,tiles$xmax,tiles$ymax,
    col=vapply(tiles$outer,localignr_treemap_color,character(1)),border='white',lwd=.7)
  w <- tiles$xmax-tiles$xmin; h <- tiles$ymax-tiles$ymin
  label <- ifelse(nzchar(tiles$inner_name),
    paste(tiles$outer_name,tiles$inner_name,sep=' / '), tiles$outer_name)
  # Show a shorter nested label if the full path cannot fit.
  long <- graphics::strwidth(label,cex=.75)>w*.94 & nzchar(tiles$inner_name)
  label[long] <- tiles$inner_name[long]
  show <- h>.055 & w>.07 & graphics::strwidth(label,cex=.75)<w*.94
  if(any(show)) graphics::text((tiles$xmin[show]+tiles$xmax[show])/2,
    (tiles$ymin[show]+tiles$ymax[show])/2,label[show],cex=.75,col='white')
  # Outline outer groups; nested tiles share the parent color.
  bounds <- lapply(split(seq_len(nrow(tiles)), match(tiles$outer,unique(tiles$outer))), function(j)
    c(min(tiles$xmin[j]),min(tiles$ymin[j]),max(tiles$xmax[j]),max(tiles$ymax[j])))
  b <- do.call(rbind,bounds)
  graphics::rect(b[,1],b[,2],b[,3],b[,4],border='white',lwd=2)

}

localignr_treemap_at <- function(tiles, point) {
  if(is.null(point) || !nrow(tiles)) return(NULL)
  i <- which(point$x>=tiles$xmin & point$x<=tiles$xmax & point$y>=tiles$ymin & point$y<=tiles$ymax)
  if(length(i)) tiles[i[1L],,drop=FALSE] else NULL
}

# Induce the hierarchy from eligible directly assigned nodes, not from all
# original nodes. This recomputes species/tip membership after filtering.
localignr_treemap_eligible <- function(nodes, filter, paths=localignr_treemap_paths(nodes)) {
  if (is.null(filter) || identical(filter$mode, 'none')) return(nodes)
  if (!filter$mode %in% c('include','exclude') || !length(filter$ids))
    stop('Invalid recorded taxonomy filter.')
  selected <- match(as.character(filter$ids), nodes$taxid)
  if (anyNA(selected)) stop('Recorded filter contains taxa absent from the database composition.')
  covered <- vapply(paths, function(p) any(p %in% selected), logical(1))
  keep <- if (filter$mode == 'include') covered else !covered
  counts <- nodes$direct_sequence_count
  counts[!keep] <- 0
  active <- which(counts > 0)
  if (!length(active)) return(nodes[FALSE,,drop=FALSE])
  retained <- sort(unique(unlist(paths[active], use.names=FALSE)))
  out <- nodes[retained,,drop=FALSE]
  out$direct_sequence_count <- counts[retained]
  parent <- match(out$parent_taxid,out$taxid)
  parent[out$taxid == '1'] <- NA_integer_
  children <- tabulate(parent[!is.na(parent)], nbins=nrow(out))
  totals <- cbind(sequences=out$direct_sequence_count,
    species=as.numeric(out$rank=='species'), taxa=as.numeric(out$direct_sequence_count>0),
    tips=as.numeric(children==0L))
  # Descending depth ensures every child is propagated before its parent.
  for (i in order(lengths(paths[retained]), decreasing=TRUE)) {
    if (!is.na(parent[i])) totals[parent[i],] <- totals[parent[i],]+totals[i,]
  }
  out$subtree_sequence_count <- totals[, 'sequences']
  out$observed_species_count <- totals[, 'species']
  out$observed_taxid_count <- totals[, 'taxa']
  out$observed_tip_count <- totals[, 'tips']
  out
}
