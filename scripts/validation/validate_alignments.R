# Reference traversal deliberately does not use LocAlignR's index or field helpers.
reference_xml <- function(path) {
  doc <- XML::xmlParse(path, useInternalNodes=TRUE, replaceEntities=FALSE,
                       validate=FALSE, options=XML::NONET)
  it <- XML::getNodeSet(doc, '/BlastOutput/BlastOutput_iterations/Iteration')
  text <- function(n, tag) {
    x <- XML::getNodeSet(n, paste0('./',tag))
    if (length(x)==0L) NA_character_ else XML::xmlValue(x[[1L]])
  }
  records <- list(); hits_per_query <- integer(length(it))
  for (i in seq_along(it)) {
    hits <- XML::getNodeSet(it[[i]], './Iteration_hits/Hit')
    hits_per_query[i] <- length(hits)
    for (j in seq_along(hits)) {
      hs <- XML::getNodeSet(hits[[j]], './Hit_hsps/Hsp')
      for (k in seq_along(hs)) {
        n <- hs[[k]]
        tags <- c(q_from='query-from',q_to='query-to',h_from='hit-from',h_to='hit-to',
                  q_frame='query-frame',h_frame='hit-frame',bitscore='bit-score',evalue='evalue',
                  identity='identity',positives='positive',gaps='gaps',alignment_length='align-len')
        vals <- lapply(tags, function(t) as.numeric(text(n,paste0('Hsp_',t))))
        records[[length(records)+1L]] <- c(list(query_iteration=i,hit_index=j,hsp_index=k,
          query_id=text(it[[i]],'Iteration_query-def'),subject_id=text(hits[[j]],'Hit_id'),
          query_length=as.numeric(text(it[[i]],'Iteration_query-len')),
          subject_length=as.numeric(text(hits[[j]],'Hit_len')),
          qseq=text(n,'Hsp_qseq'),hseq=text(n,'Hsp_hseq'),mid=text(n,'Hsp_midline')),vals)
      }
    }
  }
  list(records=records, iterations=length(it), nohits=sum(hits_per_query==0L),
       query_defs=vapply(it,text,character(1),tag='Iteration_query-def'),
       hits_per_query=hits_per_query, doc=doc)
}

# Independent of the application classifier. Midline evidence is not an
# independent retranslation of the original FASTA; keep the counts separate.
validation_identity_counts <- function(qseq, hseq, midline, program) {
  q <- toupper(strsplit(qseq, '', fixed=TRUE)[[1L]])
  h <- toupper(strsplit(hseq, '', fixed=TRUE)[[1L]])
  stopifnot(length(q) == length(h))
  direct <- q == h & q != '-' & h != '-'
  masked <- rep(FALSE, length(q))
  if (program %in% c('blastp','blastx','tblastn','tblastx') &&
      length(midline)==1L && !is.na(midline) && nchar(midline)==length(q)) {
    m <- toupper(strsplit(midline, '', fixed=TRUE)[[1L]])
    for (i in which(!direct & (q=='X' | h=='X'))) {
      other <- if(q[i]=='X') h[i] else q[i]
      masked[i] <- grepl('^[ACDEFGHIKLMNPQRSTVWY*]$', other) && m[i]==other
    }
  }
  list(direct=sum(direct), masked=sum(masked), total=sum(direct | masked))
}

validate_xml <- function(path, program, app, check, output, reference=NULL, exports=TRUE) {
  ref <- if(is.null(reference)) reference_xml(path) else reference
  doc <- app$localignr_read_alignment_xml(path)
  idx <- app$localignr_alignment_index(doc)
  df <- app$parse_blast_xml_to_df(doc)
  rr <- ref$records; n <- length(rr)
  check('HSP count', n, nrow(idx$keys)); check('table rows', n, nrow(df))
  check('query iterations',ref$iterations,length(XML::getNodeSet(doc,'//Iteration')))
  check('program',program,idx$program)
  if (!n || n != nrow(idx$keys) || n != nrow(df)) return(invisible(NULL))
  step <- switch(program, blastp=c(1,1),blastn=c(1,1),blastx=c(3,1),tblastn=c(1,3),tblastx=c(3,3))
  ex <- app$localignr_export_results(df,idx,app$empty_subject_meta())
  fieldmap <- c(query_id='query_ID',subject_id='hit_ID',q_from='hsp_q_begin',q_to='hsp_q_end',h_from='hsp_h_begin',h_to='hsp_h_end',bitscore='bitscore',evalue='eval',identity='identities',positives='positives',gaps='gaps',alignment_length='alignment_length',q_frame='query_frame',h_frame='subject_frame',query_length='query_length',subject_length='subject_length')
  identity_audit <- vector("list", n)
  for (i in seq_len(n)) {
    r <- rr[[i]]; h <- app$localignr_alignment_hsp(idx,i); label <- paste0('HSP ',i,': ')
    ck <- function(name,a,b) check(paste0(label,name),a,b)
    for (f in c('query_iteration','hit_index','hsp_index')) ck(f,r[[f]],h$key[[f]])
    for (f in setdiff(names(r),c('query_iteration','hit_index','hsp_index'))) ck(f,r[[f]],h[[f]])
    ck('exact numeric bit score',TRUE,identical(r$bitscore,h$bitscore))
    ck('exact numeric E-value',TRUE,identical(r$evalue,h$evalue))
    for (f in names(fieldmap)) {
      x <- ex[[fieldmap[[f]]]][i]; if(is.numeric(r[[f]])) x <- as.numeric(x)
      ck(paste('export',f),r[[f]],x)
      if(f %in% c('bitscore','evalue')) ck(paste('exact numeric export',f),TRUE,identical(r[[f]],x))
    }
    q <- strsplit(r$qseq,'',fixed=TRUE)[[1]]; s <- strsplit(r$hseq,'',fixed=TRUE)[[1]]
    ck('aligned length',length(q),r$alignment_length); ck('subject aligned length',length(s),length(q))
    counts <- validation_identity_counts(r$qseq,r$hseq,r$mid,program)
    ck('identity from residues and masking evidence',r$identity,counts$total)
    identity_audit[[i]] <- data.frame(hsp=i, query_iteration=r$query_iteration,
      hit_index=r$hit_index, hsp_index=r$hsp_index, reported=r$identity,
      direct=counts$direct, masked=counts$masked, adjusted=counts$total)
    if(!is.na(r$gaps)) ck('gaps from residues',sum(q=='-' | s=='-'),r$gaps)
    ck('coverage percent',100*(abs(r$q_to-r$q_from)+1)/r$query_length,ex$query_span_pct[i])
    ck('identity percent',100*r$identity/r$alignment_length,ex$identity_pct[i])
    m <- app$localignr_alignment_columns(h$qseq,h$mid,h$hseq,h$q_from,h$q_to,h$h_from,h$h_to,program,h$q_frame,h$h_frame)
    ck('masked identity display classification',counts$masked,sum(m$columns$match_class=='masked identity'))
    for (axis in 1:2) {
      side <- c('query','subject')[axis]; seq <- list(q,s)[[axis]]
      endpoints <- if(axis==1) c(r$q_from,r$q_to) else c(r$h_from,r$h_to)
      frame <- if(axis==1) r$q_frame else r$h_frame
      if(step[axis]==3L && is.finite(frame) && abs(frame) %in% 1:3)
        endpoints <- sort(endpoints,decreasing=frame<0)
      # Independent coordinate oracle expands the native interval into codons/residues.
      native <- seq.int(endpoints[1],endpoints[2]); keep <- which(seq!='-')
      ck(paste(side,'native span'),length(keep)*step[axis],length(native))
      if(length(native)==length(keep)*step[axis]) {
        expected_start <- expected_end <- rep(NA_real_,length(seq))
        expected_start[keep] <- native[seq(1,length(native),by=step[axis])]
        expected_end[keep] <- native[seq(step[axis],length(native),by=step[axis])]
        ck(paste(side,'column starts'),expected_start,m$columns[[paste0(side,'_start')]])
        ck(paste(side,'column ends'),expected_end,m$columns[[paste0(side,'_end')]])
      }
    }
    # Inspect actual rendered residue text, not only its source model.
    if (length(q)<=20000L) {
      view <- app$localignr_pairwise_view(h,width=40L)
      html <- suppressWarnings(XML::htmlParse(as.character(view),asText=TRUE,useInternalNodes=TRUE))
      blocks <- XML::getNodeSet(html,'//pre[@data-lar-block]')
      rendered <- lapply(blocks,function(block) {
        spans <- XML::getNodeSet(block,'./span')
        v <- vapply(spans,XML::xmlValue,character(1)); half <- length(v)/2
        if (half==0 || half!=floor(half)) return(c('',''))
        c(paste(v[seq_len(half)],collapse=''),paste(v[half+seq_len(half)],collapse=''))
      })
      actual <- if(length(rendered)) apply(do.call(rbind,rendered),2,paste,collapse='') else c('','')
      ck('pairwise rendered residues',c(r$qseq,r$hseq),unname(actual))
    }
    for (ungapped in c(FALSE,TRUE)) {
      fa <- app$localignr_hsp_fasta(h,ungapped=ungapped)
      heads <- which(startsWith(fa,'>'))
      actual <- c(paste(fa[seq.int(heads[1]+1,heads[2]-1)],collapse=''),paste(fa[seq.int(heads[2]+1,length(fa))],collapse=''))
      expected <- c(r$qseq,r$hseq); if(ungapped) expected <- gsub('[-.]','',expected)
      ck(paste('FASTA ungapped',ungapped),expected,actual)
    }
  }
  utils::write.table(do.call(rbind, identity_audit),
    file.path(output, if(exports) 'identity_counts.tsv' else 'duplicate_identity_counts.tsv'),
    sep='\t', row.names=FALSE, quote=TRUE)
  qi <- vapply(rr,`[[`,integer(1),'query_iteration'); hi <- vapply(rr,`[[`,integer(1),'hit_index')
  for (q in unique(qi)) {
    rows <- which(qi==q); L <- rr[[rows[1]]]$query_length
    d <- app$localignr_overview_rows(idx,q,seq_len(n))
    check(paste('overview row IDs',q),rows,d$xml_row)
    check(paste('overview native starts',q),vapply(rr[rows],function(r) min(r$q_from,r$q_to),numeric(1)),d$start)
    check(paste('overview native ends',q),vapply(rr[rows],function(r) max(r$q_from,r$q_to),numeric(1)),d$end)
    cov <- integer(L)
    for (hit in unique(hi[rows])) {
      ix <- rows[hi[rows]==hit]
      positions <- unique(unlist(lapply(rr[ix],function(r) seq.int(r$q_from,r$q_to))))
      cov[positions] <- cov[positions]+1L
      model <- app$localignr_architecture_model(idx,ix[1]); a <- model$rows
      check(paste('architecture rows',q,hit),ix,a$xml_row)
      for (f in c('q_from','q_to','h_from','h_to')) check(paste('architecture',q,hit,f),vapply(rr[ix],`[[`,numeric(1),f),a[[f]])
      for (axis in 1:2) {
        prefix <- c('q','h')[axis]
        expected <- t(vapply(rr[ix],function(r) {
          xy <- c(r[[paste0(prefix,'_from')]],r[[paste0(prefix,'_to')]])
          frame <- r[[paste0(prefix,'_frame')]]
          if(step[axis]==3L && is.finite(frame) && abs(frame) %in% 1:3)
            xy <- sort(xy,decreasing=frame<0)
          xy
        },numeric(2)))
        check(paste('architecture directed start',q,hit,prefix),expected[,1],a[[paste0(prefix,'_start')]])
        check(paste('architecture directed end',q,hit,prefix),expected[,2],a[[paste0(prefix,'_end')]])
      }
      if(exports && hit==hi[rows[1]]) for(mode in c('ribbons','dotplot')) {
        svg <- app$localignr_architecture_view(model,mode=mode,export=TRUE)
        tree <- XML::xmlParse(svg,asText=TRUE,useInternalNodes=TRUE)
        nodes <- XML::getNodeSet(tree,'//*[@data-xml-row]')
        check(paste('architecture SVG HSP IDs',q,mode),sort(ix),sort(as.integer(vapply(nodes,XML::xmlGetAttr,character(1),name='data-xml-row'))))
        writeLines(svg,file.path(output,paste0('query-',q,'-',mode,'.svg')),useBytes=TRUE)
      }
    }
    segments <- app$localignr_overview_coverage(d,L)
    actual <- integer(L)
    for(j in seq_len(nrow(segments))) actual[segments$start[j]:segments$end[j]] <- segments$count[j]
    check(paste('overview per-position distinct-hit coverage',q),cov,actual)
    if(exports) {
      model <- app$localignr_overview_prepare(d,L,limit=length(unique(hi[rows])))
      svg <- app$localignr_overview_view(model,export=TRUE)
      tree <- XML::xmlParse(svg,asText=TRUE,useInternalNodes=TRUE)
      check(paste('overview SVG HSP polygons',q),nrow(d),length(XML::getNodeSet(tree,'//*[local-name()="polygon"]')))
      writeLines(svg,file.path(output,paste0('query-',q,'-overview.svg')),useBytes=TRUE)
    }
  }
  if (exports) {
    for (sep in c(',', '\t')) {
      f <- file.path(output,if(sep==',') 'results.csv' else 'results.tsv')
      app$localignr_write_delimited(ex,f,sep)
      actual <- utils::read.table(f,header=TRUE,sep=sep,quote='"',comment.char='',colClasses='character',check.names=FALSE)
      check(paste('delimited rows',sep),n,nrow(actual))
      check(paste('delimited scores',sep),as.character(ex$bitscore),actual$bitscore)
      check(paste('delimited evalues',sep),as.character(ex$eval),actual$eval)
    }
    for (scope in c('hsp','hit','query','filtered','all')) {
      expected <- switch(scope,hsp=1L,hit=which(qi==qi[1]&hi==hi[1]),query=which(qi==qi[1]),filtered=unique(c(1L,n)),all=seq_len(n))
      check(paste('report scope',scope),expected,app$localignr_report_rows(idx,scope,1L,c(1L,n)))
      f <- file.path(output,paste0(scope,'.html'))
      app$localignr_write_enhanced_report(f,doc,df,app$empty_subject_meta(),idx,scope=scope,selected=1L,filtered=c(1L,n),max_queries=2L,max_hits=2L,max_pairwise=3L)
      html <- suppressWarnings(XML::htmlParse(f,useInternalNodes=TRUE))
      check(paste('HTML rows',scope),length(expected),length(XML::getNodeSet(html,'//section[@id="table"]//tbody/tr')))
      check(paste('HTML style',scope),1L,length(XML::getNodeSet(html,'/html/head/style')))
    }
  }
  invisible(ref)
}
