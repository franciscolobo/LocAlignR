# Query-coordinate overview of reported HSPs. No residue expansion or new alignment.
localignr_overview_queries <- function(index) {
  i <- which(!duplicated(index$keys$query_iteration))
  data.frame(query_iteration = index$keys$query_iteration[i],
    label = vapply(index$query[i], localignr_alignment_text, character(1), tag = 'Iteration_query-def'),
    length = vapply(index$query[i], localignr_alignment_number, numeric(1), tag = 'Iteration_query-len'),
    stringsAsFactors = FALSE)
}

# Never interpret an absent or empty filtered row set as all hits.
localignr_overview_scope_rows <- function(index, filtered = FALSE, rows = NULL) {
  if (!isTRUE(filtered)) return(seq_len(nrow(index$keys)))
  if (is.null(rows)) return(integer())
  rows
}

localignr_overview_rows <- function(index, query, rows, meta = NULL) {
  k <- index$keys
  rows <- unique(as.numeric(rows))
  rows <- rows[is.finite(rows) & rows == floor(rows) & rows >= 1 & rows <= nrow(k)]
  rows <- rows[k$query_iteration[rows] == query]
  num <- function(tag) vapply(index$nodes[rows], localignr_alignment_number, numeric(1), tag = tag)
  id <- vapply(index$hit[rows], localignr_alignment_text, character(1), tag = 'Hit_id')
  q1 <- num('Hsp_query-from'); q2 <- num('Hsp_query-to')
  len <- num('Hsp_align-len'); ident <- num('Hsp_identity')
  identity <- ifelse(is.finite(len) & len > 0 & is.finite(ident) & ident >= 0 & ident <= len, 100 * ident / len, NA_real_)
  frame <- num('Hsp_query-frame')
  direction <- localignr_alignment_direction(q1,q2,frame,isTRUE(localignr_alignment_steps(index$program)[1L]==3L))
  taxon <- rep(NA_character_, length(rows))
  if (!is.null(meta) && all(c('id', 'taxon_phylum') %in% names(meta))) {
    taxon <- as.character(meta$taxon_phylum[localignr_match_subjects(id, meta$id)])
  }
  data.frame(k[rows, , drop = FALSE], subject = id, start = pmin(q1, q2), end = pmax(q1, q2),
    direction = direction, frame = frame, subject_from = num('Hsp_hit-from'), subject_to = num('Hsp_hit-to'),
    identity = identity, bitscore = num('Hsp_bit-score'), evalue = num('Hsp_evalue'), taxon = taxon,
    stringsAsFactors = FALSE)
}

# Merge overlapping/adjacent intervals from the same hit; each hit contributes
# at most one count per query coordinate. Native coordinates are inclusive.
localignr_overview_union <- function(start, end) {
  if (!length(start)) return(data.frame(start = numeric(), end = numeric()))
  o <- order(start, end); start <- start[o]; end <- end[o]
  group <- cumsum(c(TRUE, start[-1L] > head(cummax(end), -1L) + 1))
  data.frame(start = as.numeric(tapply(start, group, min)), end = as.numeric(tapply(end, group, max)))
}

localignr_overview_coverage <- function(d, query_length) {
  intervals <- lapply(split(d, d$hit_index), function(x) localignr_overview_union(x$start, x$end))
  u <- if (length(intervals)) do.call(rbind, intervals) else data.frame(start = numeric(), end = numeric())
  events <- data.frame(x = c(1, query_length + 1, u$start, u$end + 1),
                       delta = c(0, 0, rep(1, nrow(u)), rep(-1, nrow(u))))
  e <- stats::aggregate(delta ~ x, events, sum)
  e <- e[order(e$x), , drop = FALSE]
  data.frame(start = head(e$x, -1L), end = tail(e$x, -1L) - 1, count = head(cumsum(e$delta), -1L))
}

localignr_overview_prepare <- function(d, query_length, sort_by = 'bitscore', limit = 30L, max_hsps = 3000L) {
  stopifnot(length(query_length) == 1L, is.finite(query_length), query_length >= 1, query_length == floor(query_length))
  valid <- is.finite(d$start) & is.finite(d$end) & d$start >= 1 & d$end <= query_length &
    d$start <= d$end & d$start == floor(d$start) & d$end == floor(d$end)
  omitted <- sum(!valid); d <- d[valid, , drop = FALSE]
  by_hit <- split(d, d$hit_index)
  maximum <- function(x) if (any(is.finite(x))) max(x[is.finite(x)]) else -Inf
  minimum <- function(x) if (any(is.finite(x) & x >= 0)) min(x[is.finite(x) & x >= 0]) else Inf
  score <- vapply(by_hit, function(x) switch(sort_by,
    identity = maximum(x$identity), evalue = -minimum(x$evalue),
    coverage = {u <- localignr_overview_union(x$start, x$end); sum(u$end - u$start + 1)},
    bitscore = maximum(x$bitscore), maximum(x$bitscore)), numeric(1))
  ordered <- if (length(by_hit)) names(by_hit)[order(-score, as.numeric(names(by_hit)))] else character()
  selected <- head(ordered, as.integer(limit))
  # Keep whole hits. Do not silently truncate individual HSP sets.
  n <- vapply(by_hit[selected], nrow, integer(1))
  selected <- selected[cumsum(n) <= max_hsps]
  shown <- if (length(selected)) do.call(rbind, by_hit[selected]) else d[FALSE, , drop = FALSE]
  list(rows = shown, hits = as.integer(selected), total_hits = length(by_hit),
       total_hsps = nrow(d), invalid_hsps = omitted, query_length = query_length,
       coverage = localignr_overview_coverage(shown, query_length))
}

localignr_overview_colors <- function(d, scheme) {
  neutral <- '#a1a1aa'
  if (identical(scheme, 'taxonomy')) {
    taxa <- sort(unique(d$taxon[!is.na(d$taxon) & nzchar(d$taxon)]))
    # Bound legend size and distinguish unassigned from rare categories.
    if (length(taxa) > 12L) {
      freq <- sort(table(d$taxon[!is.na(d$taxon) & nzchar(d$taxon)]), decreasing = TRUE)
      taxa <- names(head(freq, 12L))
    }
    pal <- stats::setNames(if (length(taxa)) grDevices::hcl.colors(length(taxa), 'Dark 3') else character(), taxa)
    colors <- unname(pal[d$taxon]); missing <- is.na(d$taxon) | !nzchar(d$taxon)
    colors[is.na(colors)] <- '#71717a'; colors[missing] <- neutral
    return(list(colors = colors, labels = c(names(pal), 'Other phyla', 'Unassigned'), legend = c(unname(pal), '#71717a', neutral)))
  }
  breaks <- switch(scheme, identity = c(0, 25, 50, 75, 100),
    bitscore = c(0, 50, 100, 200, 500), evalue = c(0, 5, 10, 50, 100), c(0, 25, 50, 75, 100))
  v <- switch(scheme, bitscore = d$bitscore, evalue = ifelse(d$evalue >= 0, -log10(pmax(d$evalue, 1e-300)), NA_real_), d$identity)
  pal <- c('#dbeafe', '#93c5fd', '#3b82f6', '#1e40af', '#172554')
  labels <- switch(scheme, bitscore = c('0–<50', '50–<100', '100–<200', '200–<500', '≥500'),
    evalue = c('>1e-5', '1e-5 to >1e-10', '1e-10 to >1e-50', '1e-50 to >1e-100', '≤1e-100'),
    c('0–<25%', '25–<50%', '50–<75%', '75–<100%', '100%'))
  idx <- findInterval(v, breaks, all.inside = FALSE); idx <- pmax(1L, pmin(5L, idx))
  colors <- pal[idx]; colors[is.na(colors)] <- neutral
  list(colors = colors, labels = c(labels, 'Unavailable'), legend = c(pal, neutral))
}

# Assign overlapping HSPs to distinct subtracks. Adjacent inclusive intervals
# can share a lane, but overlapping intervals cannot.
localignr_overview_lanes <- function(start, end) {
  lane <- integer(length(start)); last <- numeric()
  for (i in order(start, end)) {
    free <- which(last < start[i])
    j <- if (length(free)) free[1L] else length(last) + 1L
    lane[i] <- j; last[j] <- end[i]
  }
  lane
}

localignr_overview_view <- function(model, scheme = 'identity', unit = 'sequence positions', selected_row = NULL, interactive = FALSE, window = NULL, export = FALSE, export_title = "Query HSP overview") {
  t <- htmltools::tags; d <- model$rows; L <- model$query_length
  if (!nrow(d) && isTRUE(export)) return(NULL)
  if (!nrow(d)) return(t$p(if (model$total_hits > 0) 'No complete hit fits the graphical HSP limit. Narrow the results table filters.' else if (model$invalid_hsps > 0) 'Matching HSPs have invalid query coordinates.' else 'No valid HSPs match these results-table filters.'))
  colors <- localignr_overview_colors(d, scheme)
  # Explicit SVG text construction avoids dependence on a plotting library or browser widget.
  esc <- function(x) as.character(htmltools::htmlEscape(as.character(x)))
  fmt <- function(x) format(x, scientific = FALSE, trim = TRUE, digits = 15)
  r <- if(is.null(window)) c(1,L) else localignr_navigation_range(L,window[1],window[2])
  if(is.null(r)) r <- c(1,L)
  span <- diff(r)+1
  x0 <- 240; w <- 700; X <- function(x) x0 + w * (x - r[1]) / span
  rect <- function(x, y, width, height, fill, title = NULL) sprintf('<rect x="%.4f" y="%.2f" width="%.4f" height="%.2f" fill="%s">%s</rect>', x,y,width,height,fill,if(is.null(title)) '' else paste0('<title>',esc(title),'</title>'))
  text <- function(x,y,label,anchor='start', title=NULL) sprintf('<text x="%.2f" y="%.2f" text-anchor="%s">%s%s</text>',x,y,anchor,esc(label),if(is.null(title)) '' else paste0('<title>',esc(title),'</title>'))
  line <- function(x1,y1,x2,y2,stroke='#94a3b8') sprintf('<line x1="%.4f" y1="%.2f" x2="%.4f" y2="%.2f" stroke="%s"/>',x1,y1,x2,y2,stroke)
  tick <- localignr_navigation_ticks(r)
  # Avoid duplicate end labels for length one.
  pieces <- c(text(8,20,'Query'), rect(x0,28,w,10,'#475569'),
    vapply(tick,function(z) text(X(z)+w/(2*span),20,fmt(z),if(z==r[1]) 'start' else if(z==r[2]) 'end' else 'middle'),character(1)))
  y <- 54
  for (hit in model$hits) {
    i <- which(d$hit_index == hit); lane <- localignr_overview_lanes(d$start[i], d$end[i]); height <- 18*max(lane)+8
    label <- d$subject[i[1L]]; if(is.na(label)) label <- '(unknown subject)'
    short <- if(nchar(label)>29) paste0(substr(label,1,26),'…') else label
    pieces <- c(pieces,text(8,y+11,paste0(hit,': ',short),title=label),line(x0,y+6,x0+w,y+6,'#e2e8f0'))
    for (j in seq_along(i)) {
      k <- i[j]; yy <- y + 18*(lane[j]-1)
      if(d$end[k]<r[1] || d$start[k]>r[2]) next
      a <- X(max(d$start[k],r[1])); b <- X(min(d$end[k],r[2])+1)
      tooltip <- paste0(label, ' | HSP ',d$hsp_index[k], ' | Query ',fmt(d$start[k]),'–',fmt(d$end[k]),
        ' | Subject ',fmt(d$subject_from[k]),'–',fmt(d$subject_to[k]),' | Query direction ',if(d$direction[k]<0) 'reverse' else 'forward',
        ' | Query frame ',d$frame[k],' | Identity ',round(d$identity[k],2),'% | Bit score ',d$bitscore[k],' | E-value ',d$evalue[k], ' | Phylum ',d$taxon[k])
      # Arrowheads are limited to segment width; very small segments remain in scale.
      tip <- if((d$direction[k]<0 && d$start[k]<r[1]) || (d$direction[k]>=0 && d$end[k]>r[2])) 0 else min(7,(b-a)/3); pos <- if(d$direction[k]<0) c(a,a+tip,b,b,a+tip) else c(a,b-tip,b,b-tip,a)
      ys <- if(d$direction[k]<0) yy+c(6,0,0,12,12) else yy+c(0,0,6,12,12)
      attrs <- if (isTRUE(interactive)) sprintf(' class="lar-hsp-segment%s" data-xml-row="%d" tabindex="0" role="button" aria-label="%s"',
        if (isTRUE(d$xml_row[k] == selected_row)) ' lar-hsp-selected' else '', d$xml_row[k],
        as.character(htmltools::htmlEscape(tooltip, attribute=TRUE))) else ''
      pieces <- c(pieces,sprintf('<polygon points="%s" fill="%s"%s><title>%s</title></polygon>',paste(sprintf('%.4f,%.2f',pos,ys),collapse=' '),colors$colors[k],attrs,esc(tooltip)))
    }
    y <- y+height
  }
  cov <- model$coverage; N <- length(model$hits); base <- y+66
  pieces <- c(pieces,text(8,y+12,'Displayed-hit coverage'),text(x0-8,y+12,fmt(N),'end'),text(x0-8,base,'0','end'),line(x0,y+18,x0,base),line(x0,base,x0+w,base))
  for(i in seq_len(nrow(cov))) {
    h <- 48*cov$count[i]/N
    if(h>0 && cov$end[i]>=r[1] && cov$start[i]<=r[2]) pieces <- c(pieces,rect(X(max(cov$start[i],r[1])),base-h,X(min(cov$end[i],r[2])+1)-X(max(cov$start[i],r[1])),h,'#39866d',paste0(fmt(cov$start[i]),'–',fmt(cov$end[i]),': ',cov$count[i],' / ',N,' displayed hits')))
  }
  pieces <- c(pieces,text(x0+w/2,base+25,paste0('Query coordinates (',unit,')'),'middle'))
  if (isTRUE(export)) return(localignr_graphic_svg(pieces,base+38,export_title,
    notes=c(sprintf('Query window: %s–%s of %s %s; showing %d of %d matching hits (%d of %d valid HSPs).',fmt(r[1]),fmt(r[2]),fmt(L),unit,N,model$total_hits,nrow(d),model$total_hsps),
      paste('Color by:',scheme), 'Coverage counts distinct displayed hits. Arrowheads indicate query direction.'),
    labels=colors$labels,colors=colors$legend))
  svg <- paste0('<svg xmlns="http://www.w3.org/2000/svg" role="group" aria-label="Query HSP overview and coverage" width="960" height="',base+38,'" viewBox="0 0 960 ',base+38,'" style="font:12px sans-serif;fill:#334155;background:#fff">',paste(pieces,collapse=''),'</svg>')
  legend <- lapply(seq_along(colors$labels),function(i) t$span(style='display:inline-block;margin:3px 12px 3px 0;',t$span(style=paste0('display:inline-block;width:12px;height:12px;margin-right:4px;background:',colors$legend[i])),colors$labels[i]))
  t$div(t$p(sprintf('Showing %d of %d matching hits (%d of %d valid HSPs). %d HSPs omitted for invalid query coordinates.',N,model$total_hits,nrow(d),model$total_hsps,model$invalid_hsps)),
    t$p('Coverage counts displayed hits, not HSPs; overlapping HSPs from a hit count only once. Arrowheads show query direction. Hover over a segment for details.'),
    t$div(style='margin-bottom:8px;',legend), t$div(style='overflow:auto;max-height:720px;border:1px solid #e2e8f0;',htmltools::HTML(svg)))
}
