# Endpoint-based visualization; no realignment or inferred residue-level matches.
localignr_architecture_model <- function(index, row) {
  stopifnot(localignr_workspace_valid_row(row, nrow(index$keys)))
  rows <- localignr_pairwise_siblings(index, row)
  h <- localignr_alignment_hsp(index, row)
  get <- function(tag) vapply(index$nodes[rows], localignr_alignment_number, numeric(1), tag=tag)
  d <- data.frame(xml_row=rows, hsp_index=index$keys$hsp_index[rows],
    q_from=get('Hsp_query-from'), q_to=get('Hsp_query-to'),
    h_from=get('Hsp_hit-from'), h_to=get('Hsp_hit-to'),
    q_frame=get('Hsp_query-frame'), h_frame=get('Hsp_hit-frame'),
    bitscore=get('Hsp_bit-score'), evalue=get('Hsp_evalue'),
    identity=get('Hsp_identity'), alignment_length=get('Hsp_align-len'))
  d$identity <- ifelse(is.finite(d$alignment_length) & d$alignment_length>0 &
    is.finite(d$identity) & d$identity>=0 & d$identity<=d$alignment_length,
    100*d$identity/d$alignment_length, NA_real_)
  valid_length <- function(x) is.finite(x) && x>=1 && x==floor(x)
  valid_axis <- function(a,b,L) is.finite(a) & is.finite(b) & a==floor(a) & b==floor(b) & pmin(a,b)>=1 & pmax(a,b)<=L
  valid <- if (valid_length(h$query_length) && valid_length(h$subject_length))
    valid_axis(d$q_from,d$q_to,h$query_length) & valid_axis(d$h_from,d$h_to,h$subject_length) else rep(FALSE,nrow(d))
  steps <- localignr_alignment_steps(h$program)
  q <- localignr_alignment_oriented(d$q_from,d$q_to,d$q_frame,isTRUE(steps[1L]==3L))
  s <- localignr_alignment_oriented(d$h_from,d$h_to,d$h_frame,isTRUE(steps[2L]==3L))
  d$q_direction <- q$direction; d$h_direction <- s$direction
  d$q_start <- q$from; d$q_end <- q$to
  d$h_start <- s$from; d$h_end <- s$to
  units <- switch(if(is.na(h$program)) '' else h$program,blastn=c('nt','nt'),blastp=c('aa','aa'),
    blastx=c('nt','aa'),tblastn=c('aa','nt'),tblastx=c('nt','nt'),c('positions','positions'))
  list(rows=d[valid,,drop=FALSE], omitted=sum(!valid), total=nrow(d), selected=row,
       query_id=h$query_id,subject_id=h$subject_id,query_length=h$query_length,
       subject_length=h$subject_length,units=units)
}

localignr_architecture_colors <- function(d, scheme) {
  if (scheme=='hsp') return(rep(c('#2563eb','#0d9488','#b45309','#9333ea','#be185d','#475569'),length.out=nrow(d)))
  v <- if (scheme=='bitscore') d$bitscore else d$identity
  breaks <- if (scheme=='bitscore') c(-Inf,50,100,200,500,Inf) else c(-Inf,25,50,75,100,Inf)
  col <- c('#dbeafe','#93c5fd','#3b82f6','#1e40af','#172554')[as.integer(cut(v,breaks,right=FALSE))]
  col[is.na(col) | !is.finite(v)] <- '#94a3b8'
  col
}

# Inclusive endpoint spans become half-open boundaries for ribbons.
localignr_architecture_edges <- function(a,b,direction) {
  if (direction<0) c(max(a,b),min(a,b)-1) else c(min(a,b)-1,max(a,b))
}

localignr_architecture_view <- function(model, mode='ribbons', scheme='identity', selected=model$selected, query_window=NULL, subject_window=NULL, export=FALSE, emphasis="highlight") {
  t <- htmltools::tags; d <- model$rows
  if (!nrow(d) && isTRUE(export)) return(NULL)
  if (!nrow(d)) return(t$p('No HSPs have valid query and subject lengths and coordinates.'))
  if (!mode %in% c('ribbons','dotplot')) mode <- 'ribbons'
  if (!scheme %in% c('identity','bitscore','hsp')) scheme <- 'identity'
  Q <- model$query_length; S <- model$subject_length
  qr <- if(is.null(query_window)) c(1,Q) else localignr_navigation_range(Q,query_window[1],query_window[2])
  sr <- if(is.null(subject_window)) c(1,S) else localignr_navigation_range(S,subject_window[1],subject_window[2])
  if(is.null(qr)) qr <- c(1,Q)
  if(is.null(sr)) sr <- c(1,S)
  qspan <- diff(qr)+1; sspan <- diff(sr)+1
  zoomed <- qspan!=Q || sspan!=S
  esc <- function(x,attribute=FALSE) as.character(htmltools::htmlEscape(as.character(x),attribute=attribute))
  fmt <- function(x) format(x,scientific=FALSE,trim=TRUE,digits=15)
  text <- function(x,y,label,anchor='start') sprintf('<text x="%.3f" y="%.3f" text-anchor="%s">%s</text>',x,y,anchor,esc(label))
  rect <- function(x,y,w,h,color) sprintf('<rect x="%.4f" y="%.4f" width="%.4f" height="%.4f" fill="%s"/>',x,y,w,h,color)
  line <- function(x1,y1,x2,y2,color='#94a3b8') sprintf('<line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s"/>',x1,y1,x2,y2,color)
  if (!emphasis %in% c('all','highlight','selected')) emphasis <- 'highlight'
  unavailable <- emphasis!='all' && !isTRUE(selected %in% d$xml_row)
  if (unavailable) emphasis <- 'all'
  cols <- localignr_architecture_colors(d,scheme)
  dimmed <- emphasis=='highlight' & d$xml_row!=selected
  paint <- ifelse(dimmed,'#94a3b8',cols)
  opacity <- ifelse(dimmed, min(.08,.6/max(1,sum(dimmed))), .27)
  edge_opacity <- ifelse(dimmed,.35,1)
  track_opacity <- ifelse(dimmed,min(.16,.8/max(1,sum(dimmed))),1)
  # Draw the selected HSP last so overlapping regions remain inspectable.
  ord <- order(d$xml_row==selected,na.last=FALSE)
  if(emphasis=="selected") ord <- ord[d$xml_row[ord]==selected]
  tooltip <- function(i) paste0('HSP ',d$hsp_index[i],' | Query ',fmt(d$q_from[i]),'–',fmt(d$q_to[i]),
    ' | Subject ',fmt(d$h_from[i]),'–',fmt(d$h_to[i]),' | Relative orientation: ',
    if(d$q_direction[i]==d$h_direction[i]) 'same' else 'opposite',
    ' | Query frame ',d$q_frame[i],' | Subject frame ',d$h_frame[i],' | Identity ',round(d$identity[i],2),
    '% | Bit score ',d$bitscore[i],' | E-value ',d$evalue[i])
  attrs <- function(i) sprintf('class="lar-architecture-hsp%s" data-xml-row="%d" tabindex="0" role="button" aria-label="%s"',
    if(isTRUE(d$xml_row[i]==selected)) ' lar-hsp-selected' else '',d$xml_row[i],esc(tooltip(i),TRUE))
  ticks <- localignr_navigation_ticks
  axis <- function(r,X,y) vapply(ticks(r),function(z) text(X(z-.5),y,fmt(z),if(z==r[1]) 'start' else if(z==r[2]) 'end' else 'middle'),character(1))
  if(mode=='ribbons') {
    # Native units are comparable only for nt/nt or aa/aa; mixed units use independent scales.
    shared <- !zoomed && model$units[1]==model$units[2] && model$units[1]!='positions'
    qscale <- if(shared) max(Q,S) else qspan; hscale <- if(shared) max(Q,S) else sspan
    X <- function(x) 40+880*(x-qr[1]+1)/qscale; Y <- function(x) 40+880*(x-sr[1]+1)/hscale
    pieces <- c(text(40,20,paste0('Query: ',model$query_id,' · ',fmt(Q),' ',model$units[1])),
      axis(qr,X,44),rect(X(qr[1]-1),52,X(qr[2])-X(qr[1]-1),12,'#cbd5e1'),
      rect(Y(sr[1]-1),190,Y(sr[2])-Y(sr[1]-1),12,'#cbd5e1'),axis(sr,Y,220),
      text(40,246,paste0('Subject: ',model$subject_id,' · ',fmt(S),' ',model$units[2])))
    pieces <- c(pieces,'<defs><clipPath id="lar-ribbon-window"><rect x="40" y="52" width="880" height="150"/></clipPath></defs><g clip-path="url(#lar-ribbon-window)">')
    for(i in ord) {
      if(max(d$q_from[i],d$q_to[i])<qr[1] || min(d$q_from[i],d$q_to[i])>qr[2] || max(d$h_from[i],d$h_to[i])<sr[1] || min(d$h_from[i],d$h_to[i])>sr[2]) next
      q <- X(localignr_architecture_edges(d$q_start[i],d$q_end[i],d$q_direction[i]))
      h <- Y(localignr_architecture_edges(d$h_start[i],d$h_end[i],d$h_direction[i]))
      # Opposite endpoint directions produce a crossing ribbon for inversions.
      pts <- paste(sprintf('%.4f,%.4f',c(q,h[2],h[1]),c(64,64,190,190)),collapse=' ')
      pieces <- c(pieces,sprintf('<g %s><title>%s</title><polygon points="%s" fill="%s" fill-opacity="%.2f" stroke="%s" stroke-opacity="%.2f" stroke-width=".7"/><g opacity="%.2f">%s%s</g></g>',
        attrs(i),esc(tooltip(i)),pts,paint[i],opacity[i],paint[i],edge_opacity[i],track_opacity[i],rect(min(q),52,abs(diff(q)),12,paint[i]),rect(min(h),190,abs(diff(h)),12,paint[i])))
    }
    pieces <- c(pieces,'</g>')
    note <- if(zoomed) 'Zoomed tracks use independent native-coordinate windows. Ribbons show only HSPs overlapping both windows; endpoints can extend beyond the view.' else if(shared) 'Tracks share a native-coordinate scale.' else 'Tracks use independent native-coordinate scales; lengths in different units are not directly comparable.'
    height <- 260
  } else {
    shared <- model$units[1]==model$units[2] && model$units[1]!='positions'
    # Bound the canvas; very unequal lengths occupy correspondingly short axes.
    scale <- min(780/qspan,600/sspan)
    pw <- if(shared) qspan*scale else 780
    ph <- if(shared) sspan*scale else 300
    bottom <- 35+ph
    X <- function(x) 100+pw*(x-qr[1]+.5)/qspan
    Y <- function(y) bottom-ph*(y-sr[1]+.5)/sspan
    # Suppress crowded tick labels on extremely short axes, retaining endpoints
    # in the axis caption instead of overlapping labels.
    qt <- if(pw>=100) ticks(qr) else numeric()
    st <- if(ph>=65) ticks(sr) else numeric()
    pieces <- c(rect(100,35,pw,ph,'#f8fafc'),line(100,35,100,bottom),line(100,bottom,100+pw,bottom),
      text(max(180,100+pw/2),bottom+40,paste0('Query (',model$units[1],'): ',fmt(qr[1]),'–',fmt(qr[2])),'middle'),
      text(8,20,paste0('Subject (',model$units[2],'): ',fmt(sr[1]),'–',fmt(sr[2]))),
      vapply(qt,function(z) text(X(z),bottom+17,fmt(z),'middle'),character(1)),
      vapply(st,function(z) text(92,Y(z)+4,fmt(z),'end'),character(1)))
    pieces <- c(pieces,sprintf('<defs><clipPath id="lar-dot-window"><rect x="100" y="35" width="%.4f" height="%.4f"/></clipPath></defs><g clip-path="url(#lar-dot-window)">',pw,ph))
    for(i in ord) {
      if(max(d$q_from[i],d$q_to[i])<qr[1] || min(d$q_from[i],d$q_to[i])>qr[2] || max(d$h_from[i],d$h_to[i])<sr[1] || min(d$h_from[i],d$h_to[i])>sr[2]) next
      x1<-X(d$q_start[i]); x2<-X(d$q_end[i]); y1<-Y(d$h_start[i]); y2<-Y(d$h_end[i])
      pieces<-c(pieces,sprintf('<g %s><title>%s</title><line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s" stroke-opacity="%.2f" stroke-width="4" stroke-linecap="round"/><line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="transparent" stroke-width="14" stroke-linecap="round"/></g>',attrs(i),esc(tooltip(i)),x1,y1,x2,y2,paint[i],edge_opacity[i],x1,y1,x2,y2))
    }
    pieces <- c(pieces,'</g>')
    note <- paste(if(shared) 'Axes share an equal native-coordinate scale.' else 'Axes use independent native-coordinate scales (mixed or unknown units).', 'Coordinates increase rightward and upward. Lines connect HSP endpoints, not individual residue matches; gaps are not resolved.')
    height <- ceiling(bottom+55)
  }
  legend <- if(scheme=='identity') 'Identity: <25%, 25–<50%, 50–<75%, 75–<100%, 100% (light to dark); gray = unavailable.' else if(scheme=='bitscore') 'Bit score: <50, 50–<100, 100–<200, 200–<500, ≥500 (light to dark); gray = unavailable.' else 'Colors distinguish HSPs (palette repeats after six).'
  display_note <- sprintf('Display: %s. %d of %d valid HSPs selected for display.',
    switch(emphasis,all='All HSPs',highlight='Highlight selected',selected='Selected only'),length(ord),nrow(d))
  if(unavailable) display_note <- paste(display_note,'Selected HSP has no valid coordinates; showing all valid HSPs.')
  if(any(dimmed)) legend <- paste(legend,'Unselected HSPs are shown in faint gray.')
  if (isTRUE(export)) {
    palette <- c('#dbeafe','#93c5fd','#3b82f6','#1e40af','#172554','#94a3b8')
    labels <- if(scheme=='identity') c('0–<25%','25–<50%','50–<75%','75–<100%','100%','Unavailable') else c('0–<50','50–<100','100–<200','200–<500','≥500','Unavailable')
    if(scheme=='hsp') {
      palette <- character(); labels <- character()
      # Group HSP labels by palette color without a potentially enormous legend.
      for(col in unique(cols)) {
        ids <- d$hsp_index[cols==col]
        labels <- c(labels,paste0('HSP ',ids[1],if(length(ids)>1) paste0(' (+',length(ids)-1,' sharing this color)') else ''))
        palette <- c(palette,col)
      }
    }
    return(localignr_graphic_svg(pieces,height,if(mode=='ribbons') 'Alignment architecture' else 'HSP endpoint dot plot',
      notes=c(paste('Query:',model$query_id,'| Subject:',model$subject_id),
        sprintf('Query window: %s–%s of %s %s; subject window: %s–%s of %s %s.',fmt(qr[1]),fmt(qr[2]),fmt(Q),model$units[1],fmt(sr[1]),fmt(sr[2]),fmt(S),model$units[2]),
        sprintf('%d of %d HSPs have valid coordinates; %d omitted. Color by: %s.',nrow(d),model$total,model$omitted,scheme),display_note,note,legend),labels=labels,colors=palette))
  }
  svg <- paste0('<svg xmlns="http://www.w3.org/2000/svg" role="group" aria-label="Alignment architecture" width="960" height="',height,'" viewBox="0 0 960 ',height,'" style="font:12px sans-serif;fill:#334155;background:#fff">',paste(pieces,collapse=''),'</svg>')
  t$div(t$p(sprintf('%d of %d HSPs have valid coordinates; %d omitted for invalid coordinates or lengths.',nrow(d),model$total,model$omitted)),
    t$p(display_note),t$p(note),t$p(legend),t$div(class='lar-architecture-plot',htmltools::HTML(svg)),
    t$p(class='lar-hint','Hover for statistics. Click a ribbon or line to open the corresponding pairwise alignment.'))
}
