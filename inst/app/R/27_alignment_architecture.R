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
  # Single-position spans have no direction unless a reported frame supplies it.
  direction <- function(a,b,f) ifelse(a==b,ifelse(is.finite(f) & f<0,-1,1),sign(b-a))
  d$q_direction <- direction(d$q_from,d$q_to,d$q_frame)
  d$h_direction <- direction(d$h_from,d$h_to,d$h_frame)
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
  if (direction<0) c(a,b-1) else c(a-1,b)
}

localignr_architecture_view <- function(model, mode='ribbons', scheme='identity', selected=model$selected, query_window=NULL, subject_window=NULL, export=FALSE) {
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
  cols <- localignr_architecture_colors(d,scheme)
  # Draw the selected HSP last so overlapping regions remain inspectable.
  ord <- order(d$xml_row==selected,na.last=FALSE)
  tooltip <- function(i) paste0('HSP ',d$hsp_index[i],' | Query ',fmt(d$q_from[i]),'–',fmt(d$q_to[i]),
    ' | Subject ',fmt(d$h_from[i]),'–',fmt(d$h_to[i]),' | Relative orientation: ',
    if(d$q_direction[i]==d$h_direction[i]) 'same' else 'opposite',
    ' | Frames ',d$q_frame[i],' / ',d$h_frame[i],' | Identity ',round(d$identity[i],2),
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
      q <- X(localignr_architecture_edges(d$q_from[i],d$q_to[i],d$q_direction[i]))
      h <- Y(localignr_architecture_edges(d$h_from[i],d$h_to[i],d$h_direction[i]))
      # Opposite endpoint directions produce a crossing ribbon for inversions.
      pts <- paste(sprintf('%.4f,%.4f',c(q,h[2],h[1]),c(64,64,190,190)),collapse=' ')
      pieces <- c(pieces,sprintf('<g %s><title>%s</title><polygon points="%s" fill="%s" fill-opacity=".42" stroke="%s" stroke-width=".7"/>%s%s</g>',
        attrs(i),esc(tooltip(i)),pts,cols[i],cols[i],rect(min(q),52,abs(diff(q)),12,cols[i]),rect(min(h),190,abs(diff(h)),12,cols[i])))
    }
    pieces <- c(pieces,'</g>')
    note <- if(zoomed) 'Zoomed tracks use independent native-coordinate windows. Ribbons show only HSPs overlapping both windows; endpoints can extend beyond the view.' else if(shared) 'Tracks share a native-coordinate scale.' else 'Tracks use independent native-coordinate scales; lengths in different units are not directly comparable.'
    height <- 260
  } else {
    X <- function(x) 100+780*(x-qr[1]+.5)/qspan; Y <- function(y) 335-300*(y-sr[1]+.5)/sspan
    pieces <- c(rect(100,35,780,300,'#f8fafc'),line(100,35,100,335),line(100,335,880,335),
      text(490,375,paste0('Query (',model$units[1],')'),'middle'),text(8,20,paste0('Subject (',model$units[2],')')),
      vapply(ticks(qr),function(z) text(X(z),352,fmt(z),'middle'),character(1)),
      vapply(ticks(sr),function(z) text(92,Y(z)+4,fmt(z),'end'),character(1)))
    pieces <- c(pieces,'<defs><clipPath id="lar-dot-window"><rect x="100" y="35" width="780" height="300"/></clipPath></defs><g clip-path="url(#lar-dot-window)">')
    for(i in ord) {
      if(max(d$q_from[i],d$q_to[i])<qr[1] || min(d$q_from[i],d$q_to[i])>qr[2] || max(d$h_from[i],d$h_to[i])<sr[1] || min(d$h_from[i],d$h_to[i])>sr[2]) next
      x1<-X(d$q_from[i]); x2<-X(d$q_to[i]); y1<-Y(d$h_from[i]); y2<-Y(d$h_to[i])
      pieces<-c(pieces,sprintf('<g %s><title>%s</title><line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="%s" stroke-width="4" stroke-linecap="round"/><line x1="%.4f" y1="%.4f" x2="%.4f" y2="%.4f" stroke="transparent" stroke-width="14" stroke-linecap="round"/></g>',attrs(i),esc(tooltip(i)),x1,y1,x2,y2,cols[i],x1,y1,x2,y2))
    }
    pieces <- c(pieces,'</g>')
    note <- 'Independent native-coordinate axes increase rightward and upward. Lines connect HSP endpoints, not individual residue matches; gaps are not resolved.'
    height <- 390
  }
  legend <- if(scheme=='identity') 'Identity: <25%, 25–<50%, 50–<75%, 75–<100%, 100% (light to dark); gray = unavailable.' else if(scheme=='bitscore') 'Bit score: <50, 50–<100, 100–<200, 200–<500, ≥500 (light to dark); gray = unavailable.' else 'Colors distinguish HSPs (palette repeats after six).'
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
        sprintf('%d of %d HSPs have valid coordinates; %d omitted. Color by: %s.',nrow(d),model$total,model$omitted,scheme),note,legend),labels=labels,colors=palette))
  }
  svg <- paste0('<svg xmlns="http://www.w3.org/2000/svg" role="group" aria-label="Alignment architecture" width="960" height="',height,'" viewBox="0 0 960 ',height,'" style="font:12px sans-serif;fill:#334155;background:#fff">',paste(pieces,collapse=''),'</svg>')
  t$div(t$p(sprintf('%d of %d HSPs have valid coordinates; %d omitted for invalid coordinates or lengths. Only HSPs intersecting the current windows are visible.',nrow(d),model$total,model$omitted)),
    t$p(note),t$p(legend),t$div(class='lar-architecture-plot',htmltools::HTML(svg)),
    t$p(class='lar-hint','Hover for statistics. Click a ribbon or line to open the corresponding pairwise alignment.'))
}
