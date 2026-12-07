# Pairwise display only: no realignment or inferred substitution scores.
localignr_pairwise_palette <- function(scheme, residues, classes) {
  match_palette <- c(identity = '#CDEBDD', positive = '#FFE4A8', mismatch = '#F7CACA', gap = '#E5E7EB', 'masked identity' = '#D5DEE9')
  if (scheme == 'match') return(unname(match_palette[classes]))
  # Fixed residue groups, not context-dependent ClustalX consensus coloring.
  groups <- list(hydrophobic = 'AVILMFWY', polar = 'STNQ', basic = 'KRH', acidic = 'DE', special = 'CGP')
  colors <- c('#D7E8FA', '#D7EED9', '#E4D8FA', '#F7CACA', '#FFE4A8')
  if (scheme == 'clustal') {
    groups <- list(blue='AILMFWV', red='KR', green='NQST', pink='C', orange='G', yellow='P', cyan='HY', purple='DE')
    colors <- c('#C8DDF8','#F7CACA','#D7EED9','#F6D6E8','#FFD9B2','#FFF0AE','#C9EEEE','#E4D8FA')
  }
  out <- rep('#FFFFFF', length(residues))
  for (i in seq_along(groups)) out[toupper(residues) %in% strsplit(groups[[i]], '', fixed=TRUE)[[1L]]] <- colors[i]
  out[residues == '-'] <- '#E5E7EB'
  out[classes == 'masked identity'] <- '#D5DEE9'
  out
}

localignr_pairwise_schemes <- function(program) {
  choices <- c('Identity / substitution'='match', 'Plain BLAST text'='plain')
  if (length(program)==1L && !is.na(program) && tolower(program) %in% c('blastp','blastx','tblastn','tblastx'))
    choices <- c(choices, 'Amino acid properties'='properties', 'Clustal-style residue colors'='clustal')
  choices
}

localignr_pairwise_siblings <- function(index, row) {
  key <- index$keys[row, , drop=FALSE]
  which(index$keys$query_iteration == key$query_iteration & index$keys$hit_index == key$hit_index)
}

localignr_pairwise_text <- function(hsp, width=40L) {
  wrap_alignment_with_coords(hsp$qseq, hsp$mid, hsp$hseq, hsp$q_from, hsp$q_to,
                             hsp$h_from, hsp$h_to, width=width, program=hsp$program, q_frame=hsp$q_frame, h_frame=hsp$h_frame)
}

localignr_pairwise_view <- function(hsp, scheme='match', width=40L, font=13L) {
  if (!scheme %in% unname(localignr_pairwise_schemes(hsp$program))) scheme <- 'match'
  stopifnot(length(width)==1L, is.finite(width), width==floor(width), width>=10, width<=120,
            length(font)==1L, is.finite(font), font>=10, font<=22)
  t <- htmltools::tags
  plain <- localignr_pairwise_text(hsp, width)
  style <- sprintf('font-family: monospace; font-size: %spx; line-height: 1.65; white-space: pre; overflow-x: auto; background: #fff; color: #17212b;', font)
  stat <- function(x, n) {
    if (length(x)!=1L || length(n)!=1L || !is.finite(x) || !is.finite(n) || n<=0) return('not reported')
    sprintf('%s/%s (%.1f%%)', x, n, 100*x/n)
  }
  summary <- t$div(class='localignr-pairwise-stats',
    t$strong('Identities: '), stat(hsp$identity,hsp$alignment_length), ' | ',
    t$strong('Positives: '), stat(hsp$positives,hsp$alignment_length), ' | ',
    t$strong('Gaps: '), stat(hsp$gaps,hsp$alignment_length))
  fallback <- function(note=NULL) {
    chunks <- strsplit(plain,"\n\n",fixed=TRUE)[[1L]]
    block <- 0L
    t$div(summary, if (!is.null(note)) t$p(note), lapply(chunks,function(chunk) {
      if(startsWith(chunk,"Query ")) { block <<- block+1L; t$pre(style=style, `data-lar-block`=block,chunk) }
      else t$pre(style=style,chunk)
    }))
  }
  if (scheme=='plain') return(fallback())
  model <- tryCatch(localignr_alignment_columns(hsp$qseq,hsp$mid,hsp$hseq,hsp$q_from,hsp$q_to,
                    hsp$h_from,hsp$h_to,hsp$program,hsp$q_frame,hsp$h_frame), error=function(e) NULL)
  if (is.null(model)) return(fallback())
  cols <- model$columns
  # Avoid creating unbounded DOM nodes for unusually long genomic HSPs.
  if (nrow(cols)>20000L) return(fallback('Coloring omitted for alignments over 20,000 columns; full text is available.'))
  fmt <- function(x) if (is.na(x)) '-' else format(x, scientific=FALSE, trim=TRUE)
  coord <- function(a,b) if (is.na(a)) 'unavailable' else if (a==b) fmt(a) else paste(fmt(a),fmt(b),sep='..')
  endpoint <- function(x, last=FALSE) { x <- x[!is.na(x)]; if (!length(x)) '-' else fmt(if(last) tail(x,1L) else x[1L]) }
  cw <- max(6L,nchar(vapply(c(cols$query_start,cols$query_end,cols$subject_start,cols$subject_end),fmt,character(1))))
  prefix <- function(label,x) sprintf(paste0('%-5s %',cw,'s  '),label,endpoint(x))
  suffix <- function(x) sprintf(paste0('  %',cw,'s'),endpoint(x,TRUE))
  qcolors <- localignr_pairwise_palette(scheme,cols$query,cols$match_class)
  hcolors <- localignr_pairwise_palette(scheme,cols$subject,cols$match_class)
  tooltip <- vapply(seq_len(nrow(cols)), function(i) paste0('Column ',i,' | Query ',cols$query[i],' (',coord(cols$query_start[i],cols$query_end[i]),') | Subject ',cols$subject[i],' (',coord(cols$subject_start[i],cols$subject_end[i]),') | ',cols$match_class[i], if(cols$match_class[i]=='masked identity') ' (midline supports identity; X preserved as reported)' else ''),character(1))
  residue <- function(i, side) t$span(style=paste0('background-color:',if(side=='query') qcolors[i] else hcolors[i],';color:#17212b;'),title=tooltip[i],cols[[side]][i])
  blocks <- lapply(seq(1L,nrow(cols),by=width),function(start) {
    ix <- start:min(start+width-1L,nrow(cols)); x <- cols[ix,,drop=FALSE]
    # htmltools may insert formatting newlines between sibling tags. Inside
    # <pre> those become visible line breaks. Serialize each escaped residue
    # span separately and concatenate with no separator; only the two explicit
    # newlines below should separate the three alignment rows.
    esc <- function(z) as.character(htmltools::htmlEscape(z))
    spans <- function(side) paste0(vapply(ix, function(i)
      as.character(residue(i, side)), character(1)), collapse='')
    markup <- paste0(
      esc(prefix('Query',x$query_start)), spans('query'), esc(suffix(x$query_end)), '\n',
      strrep(' ',cw+8L), esc(paste0(x$midline,collapse='')), '\n',
      esc(prefix('Sbjct',x$subject_start)), spans('subject'), esc(suffix(x$subject_end)))
    t$pre(style=style, `data-lar-block`=floor((start-1)/width)+1L, htmltools::HTML(markup))
  })
  legend <- switch(scheme, match=c('identity','positive','mismatch','gap'),properties=c('hydrophobic','polar','basic','acidic','special','gap'),clustal=c('AILMFWV','KR','NQST','C','G','P','HY','DE','gap'))
  sample <- switch(scheme,match=rep('A',4),properties=c('A','S','K','D','G','-'),clustal=c('A','K','N','C','G','P','H','D','-'))
  if (any(cols$match_class == "masked identity")) {
    legend <- c(legend, "masked identity"); sample <- c(sample, "X")
  }
  colors <- localignr_pairwise_palette(scheme,sample,legend)
  t$div(summary,
    if (!model$midline_valid) t$p('Midline missing or invalid; positive substitutions cannot be identified.'),
    if (!model$query_axis$valid) t$p(paste('Query coordinates unavailable:',model$query_axis$reason)),
    if (!model$subject_axis$valid) t$p(paste('Subject coordinates unavailable:',model$subject_axis$reason)),
    t$div(style='display:flex;flex-wrap:wrap;gap:8px;margin:8px 0;',lapply(seq_along(legend),function(i) t$span(style=paste0('padding:2px 5px;color:#17212b;background:',colors[i]),legend[i]))),
    blocks)
}
