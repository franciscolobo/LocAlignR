# Offline scoped report; the legacy DT report remains available separately.
localignr_report_rows <- function(index, scope='query', selected=NULL, filtered=NULL) {
  k <- index$keys
  if (identical(scope,'all')) return(seq_len(nrow(k)))
  if (identical(scope,'filtered')) {
    if (is.null(filtered)) stop('Results-table filters are not synchronized. Open the results table first.')
    if (!is.numeric(filtered) || anyNA(filtered) || any(!is.finite(filtered) | filtered != floor(filtered) | filtered < 1 | filtered > nrow(k))) stop('Invalid filtered row indices.')
    return(sort(unique(as.integer(filtered))))
  }
  if (!scope %in% c('hsp','hit','query')) stop('Unknown report scope.')
  if (!localignr_workspace_valid_row(selected,nrow(k))) stop('Select an HSP in the results table first.')
  if (scope=='hsp') return(as.integer(selected))
  if (scope=='hit') return(localignr_pairwise_siblings(index,selected))
  which(k$query_iteration==k$query_iteration[selected])
}

localignr_report_sections <- function() c('Search information'='search','Results table'='table',
  'HSP overview'='overview','Alignment architecture and dot plot'='architecture',
  'Pairwise alignments'='pairwise','Taxonomic composition'='taxonomy','Reproducibility'='reproducibility')

localignr_report_table <- function(data, interactive=FALSE, progress=NULL) {
  t <- htmltools::tags
  numeric_cols <- intersect(names(data),c('xml_row','query_iteration','hit_index','hsp_index','hsp_q_begin','hsp_q_end','hsp_h_begin','hsp_h_end','bitscore','eval','identity_pct','query_span_pct','query_length','subject_length','alignment_length','identities','positives','gaps','query_frame','subject_frame','query_span_native','HSPs','Hits'))
  t$div(class='report-table-wrap', t$table(class=if(interactive) 'report-table sortable' else 'report-table',
    t$thead(t$tr(lapply(names(data),function(n) t$th(scope='col',`data-numeric`=if(n %in% numeric_cols) 'true' else 'false',if(interactive) t$button(type='button',n) else n)))),
    t$tbody(lapply(seq_len(nrow(data)),function(i) {
      row <- t$tr(lapply(data,function(v) t$td(if(is.na(v[i])) '' else as.character(v[i]))))
      if(i %% 100L == 0L || i == nrow(data)) localignr_progress_emit(progress,"Building results table",i,nrow(data))
      row
    }))))
}

localignr_report_svg <- function(svg, prefix) {
  if (is.null(svg)) return(htmltools::tags$p('No valid coordinates for this graphic.'))
  svg <- sub('^<\\?xml[^>]*>\\s*','',svg,perl=TRUE)
  svg <- gsub(' tabindex="0" role="button"','',svg,fixed=TRUE)
  # Multiple inline SVGs must not share clip-path IDs.
  for (id in c('lar-ribbon-window','lar-dot-window')) {
    svg <- gsub(paste0('id="',id,'"'),paste0('id="',prefix,'-',id,'"'),svg,fixed=TRUE)
    svg <- gsub(paste0('url(#',id,')'),paste0('url(#',prefix,'-',id,')'),svg,fixed=TRUE)
  }
  htmltools::tags$div(class='report-graphic',htmltools::HTML(svg))
}

localignr_write_enhanced_report <- function(file, xml_doc, df, subject_meta, index=localignr_alignment_index(xml_doc),
    scope='query', selected=NULL, filtered=NULL, sections=unname(localignr_report_sections()),
    overview_color='identity', overview_sort='bitscore', overview_limit=30L,
    architecture_color='identity', scheme='match', width=40L, font=13L,
    annotation_database=NULL, max_queries=20L, max_hits=40L, max_pairwise=100L, max_residues=100000L, progress=NULL) {
  localignr_progress_emit(progress,"Preparing report data")
  t <- htmltools::tags
  rows <- localignr_report_rows(index,scope,selected,filtered)
  if (!length(rows)) stop('No HSPs match the report scope.')
  if (!all(sections %in% unname(localignr_report_sections()))) stop('Unknown report section.')
  k <- index$keys[rows,,drop=FALSE]
  queries <- unique(k$query_iteration)
  hits <- rows[!duplicated(k[c('query_iteration','hit_index')])]
  # Prioritize selected HSP, then stable XML order, without changing table order.
  prioritized <- function(x) if (length(selected)==1L && selected %in% x) c(selected,setdiff(x,selected)) else x
  root <- XML::xmlRoot(xml_doc)
  val <- function(tag) localignr_alignment_text(root,tag)
  params <- XML::getNodeSet(root,'BlastOutput_param/Parameters/*')
  data <- localignr_export_results(df,index,subject_meta)[rows,,drop=FALSE]
  version <- tryCatch(as.character(utils::packageVersion('LocAlignR')),error=function(e) 'development')
  section <- function(id,title,...) t$section(id=id,t$h2(title),...)
  detail <- function(label,...) t$details(t$summary(label),...)
  counted <- function(items, stage, fn) {
    localignr_progress_emit(progress,stage,0L,length(items))
    lapply(seq_along(items),function(i) {
      result <- fn(items[[i]])
      localignr_progress_emit(progress,stage,i,length(items))
      result
    })
  }
  parts <- list()
  if ('search' %in% sections) parts$search <- section('search','Search information',
    localignr_report_table(data.frame(Field=c('Program','Aligner version','Search database',vapply(params,XML::xmlName,character(1))),
      Value=c(val('BlastOutput_program'),val('BlastOutput_version'),val('BlastOutput_db'),vapply(params,XML::xmlValue,character(1))))))
  if ('table' %in% sections) localignr_progress_emit(progress,"Building results table",0L,nrow(data))
  if ('table' %in% sections) parts$table <- section('table','Alignment results',
    t$label(`for`='report-search','Search all columns'),t$input(id='report-search',type='search',placeholder='Search results'),
    t$p(id='report-count',`aria-live`='polite',paste(nrow(data),'HSPs')),localignr_report_table(data,TRUE,progress))
  if ('overview' %in% sections) {
    qshow <- head(queries,max_queries)
    unit <- if(index$program %in% c('blastn','blastx','tblastx')) 'nt' else if(index$program %in% c('blastp','tblastn')) 'aa' else 'sequence positions'
    parts$overview <- section('overview','HSP overview',t$p(sprintf('Showing up to %d hits per query; %d of %d queries illustrated. Coverage counts displayed hits only.',overview_limit,length(qshow),length(queries))),
      counted(qshow,"Rendering HSP overviews",function(q) {
        r <- rows[k$query_iteration==q]; L <- localignr_alignment_number(index$query[[r[1L]]],'Iteration_query-len')
        label <- paste('Query',q,localignr_alignment_text(index$query[[r[1L]]],'Iteration_query-def'))
        if (!is.finite(L)||L<1||L!=floor(L)) return(detail(label,t$p('Query length unavailable.')))
        m <- localignr_overview_prepare(localignr_overview_rows(index,q,r,subject_meta),L,overview_sort,overview_limit)
        detail(label,localignr_report_svg(localignr_overview_view(m,overview_color,unit,export=TRUE,export_title=label),paste0('q',q)))
      }))
  }
  if ('architecture' %in% sections) {
    shown <- head(hits,max_hits)
    parts$architecture <- section('architecture','Alignment architecture',t$p(sprintf('%d of %d hits illustrated; only HSPs within report scope are drawn. Dot plots connect HSP endpoints.',length(shown),length(hits))),
      counted(shown,"Rendering alignment architecture",function(r) {
        m <- localignr_architecture_model(index,r)
        m$rows <- m$rows[m$rows$xml_row %in% rows,,drop=FALSE]
        m$total <- sum(localignr_pairwise_siblings(index,r) %in% rows); m$omitted <- m$total-nrow(m$rows)
        detail(paste('Query',index$keys$query_iteration[r],'· Hit',index$keys$hit_index[r],m$subject_id),
          localignr_report_svg(localignr_architecture_view(m,'ribbons',architecture_color,selected=NA_integer_,export=TRUE,emphasis='all'),paste0('r',r)),
          localignr_report_svg(localignr_architecture_view(m,'dotplot',architecture_color,selected=NA_integer_,export=TRUE,emphasis='all'),paste0('d',r)))
      }))
  }
  if ('pairwise' %in% sections) {
    candidates <- head(prioritized(rows),max_pairwise)
    sizes <- vapply(index$nodes[candidates],function(n) nchar(localignr_alignment_text(n,'Hsp_qseq')),integer(1))
    sizes[is.na(sizes)] <- 0L
    shown <- candidates[cumsum(as.double(sizes))<=max_residues]
    parts$pairwise <- section('pairwise','Pairwise alignments',t$p(sprintf('%d of %d HSPs illustrated (limits: %d HSPs and %d alignment columns). All scoped HSPs remain in the results table when included.',length(shown),length(rows),max_pairwise,max_residues)),
      counted(shown,"Rendering pairwise alignments",function(r) {
        h <- localignr_alignment_hsp(index,r)
        detail(paste('Query',h$key$query_iteration,'· Hit',h$key$hit_index,'· HSP',h$key$hsp_index),
          t$p(localignr_hsp_export_header(h,'query')),t$p(localignr_hsp_export_header(h,'subject')),
          t$p(paste('Bit score:',data$bitscore[match(r,rows)],'· E-value:',data$eval[match(r,rows)])),
          localignr_pairwise_view(h,scheme,width,font))
      }))
  }
  if ('taxonomy' %in% sections) {
    localignr_progress_emit(progress,"Preparing taxonomic composition")
    rank <- intersect(c('taxon_phylum','taxon_name'),names(data))
    if(length(rank)) {
      labels <- as.character(data[[rank[1L]]]); labels[is.na(labels)|!nzchar(labels)] <- 'Unassigned'
      # Count HSPs and distinct query-hit pairs, not unique biological subjects.
      counts <- sort(table(labels),decreasing=TRUE)
      tx <- data.frame(Taxon=names(counts),HSPs=as.integer(counts),Hits=vapply(names(counts),function(l) nrow(unique(k[labels==l,c('query_iteration','hit_index'),drop=FALSE])),integer(1)))
      parts$taxonomy <- section('taxonomy','Taxonomic composition',t$p(paste('Grouped by',rank[1L],'; hits are distinct query-hit pairs.')),localignr_report_table(tx))
    } else parts$taxonomy <- section('taxonomy','Taxonomic composition',t$p('No taxonomic annotation available.'))
  }
  if ('reproducibility' %in% sections) parts$reproducibility <- section('reproducibility','Reproducibility',
    t$p(paste('LocAlignR',version,'· Generated',format(Sys.time(),'%Y-%m-%d %H:%M:%S %Z'))),
    t$p(paste('Aligner:',val('BlastOutput_version'))),t$p(paste('Annotation database:',if(is.null(annotation_database)) 'not recorded' else annotation_database)),
    t$p(sprintf('Source XML contains %d query iterations (including no-hit queries). The report table contains HSPs only.',length(XML::getNodeSet(xml_doc,'//Iteration')))),
    t$p('Search parameters are those recorded in the XML. No alignments are recomputed.'))
  css <- 'body{font:15px/1.55 system-ui,-apple-system,BlinkMacSystemFont,sans-serif;color:#263648;background:#f1f5f9;max-width:1250px;margin:24px auto;padding:0 20px}
.report-header{background:#263b4e;color:#fff;padding:24px 28px;border-radius:10px 10px 0 0}
.report-header h1{font-size:28px;margin:0 0 8px;color:#fff}.report-header p{margin:0;color:#dbe7f0}
nav{background:#fff;padding:12px 24px;border:1px solid #dce3e9;border-radius:0 0 10px 10px}nav a{display:inline-block;margin:4px 16px 4px 0;color:#245d91;font-weight:600;text-decoration:none}nav a:hover{text-decoration:underline}
section{background:#fff;border:1px solid #dce3e9;border-radius:8px;padding:20px 24px;margin:20px 0;scroll-margin-top:12px}section h2{font-size:21px;color:#263b4e;margin:0 0 16px;border-bottom:2px solid #c4d8e8;padding-bottom:10px}
section p{margin:8px 0;overflow-wrap:anywhere}details{border:1px solid #dce3e9;padding:12px;margin:10px 0;border-radius:6px;background:#f8fafc}summary{cursor:pointer;font-weight:600;color:#245d91;overflow-wrap:anywhere}details[open] summary{margin-bottom:12px}
.report-table{border-collapse:collapse;font-size:13px;width:100%;background:#fff}.report-table td,.report-table th{border:1px solid #dce3e9;padding:8px;text-align:left;vertical-align:top}.report-table th{background:#e3edf5;color:#263b4e;position:sticky;top:0;z-index:1}.report-table tbody tr:nth-child(even){background:#f4f7fa}.report-table tbody tr:hover{background:#e7f0f8}.report-table th button{font:inherit;font-weight:bold;color:inherit;border:0;background:transparent;cursor:pointer;text-align:left}.report-table th[aria-sort=ascending] button:after{content:" ▲"}.report-table th[aria-sort=descending] button:after{content:" ▼"}
.report-table-wrap{overflow:auto;max-height:560px;border:1px solid #dce3e9;border-radius:5px}.report-graphic{background:#fff;border:1px solid #dce3e9;border-radius:5px;padding:8px;margin:10px 0;overflow:auto}.report-graphic svg{max-width:100%;height:auto}pre{overflow:auto}input[type=search]{font:inherit;padding:8px 12px;width:min(400px,90%);border:1px solid #a9bccc;border-radius:5px;margin:0 10px}#report-count{color:#536b7f;font-size:13px}a:focus-visible,button:focus-visible,summary:focus-visible,input:focus-visible{outline:2px solid #3574aa;outline-offset:3px}
@media(max-width:600px){body{padding:0 10px;margin:10px auto}section,.report-header,nav{padding:14px}input[type=search]{margin:6px 0}}@media print{body{background:#fff;margin:0;max-width:none;padding:0}section{break-inside:auto;border:0;padding:12px 0}.report-table-wrap{max-height:none;overflow:visible}.report-table th{position:static}nav,input[type=search]{display:none}.report-header{background:#fff;color:#263648}.report-header h1,.report-header p{color:#263648}}'
  js <- "(()=>{const table=document.querySelector('.sortable');if(!table)return;const body=table.tBodies[0],rows=Array.from(body.rows),search=document.getElementById('report-search');search.addEventListener('input',()=>{const q=search.value.toLowerCase();let n=0;rows.forEach(r=>{r.hidden=!r.textContent.toLowerCase().includes(q);if(!r.hidden)n++});document.getElementById('report-count').textContent=n+' of '+rows.length+' HSPs'});Array.from(table.tHead.rows[0].cells).forEach((th,i)=>th.querySelector('button').addEventListener('click',()=>{const asc=th.getAttribute('aria-sort')!=='ascending';Array.from(table.tHead.rows[0].cells).forEach(x=>x.removeAttribute('aria-sort'));th.setAttribute('aria-sort',asc?'ascending':'descending');const num=th.dataset.numeric==='true';rows.sort((a,b)=>{const x=a.cells[i].textContent,y=b.cells[i].textContent;if(!x||!y)return !x&&!y?0:!x?1:-1;const z=num&&Number.isFinite(Number(x))&&Number.isFinite(Number(y))?Number(x)-Number(y):x.localeCompare(y);return asc?z:-z});rows.forEach(r=>body.appendChild(r))}))})();"
  titles <- stats::setNames(names(localignr_report_sections()),unname(localignr_report_sections()))
  page <- t$html(lang='en',t$head(t$meta(charset='UTF-8'),t$meta(name='viewport',content='width=device-width, initial-scale=1'),t$title('LocAlignR alignment report'),t$style(htmltools::HTML(css))),
    t$body(t$header(class='report-header',t$h1('LocAlignR alignment report'),t$p(sprintf('Scope: %s · %d queries with hits · %d hits · %d HSPs',scope,length(queries),length(hits),length(rows)))),
      t$nav(lapply(names(parts),function(id)t$a(href=paste0('#',id),titles[[id]]))),unname(parts),t$script(htmltools::HTML(js))))
  # as.character() uses renderTags(), which extracts the head separately.
  # This page contains only native tags and inline assets; render it intact.
  localignr_progress_emit(progress,"Writing standalone HTML document")
  writeLines(enc2utf8(paste0('<!DOCTYPE html>\n',htmltools::doRenderTags(page))),file,useBytes=TRUE)
  invisible(file)
}
