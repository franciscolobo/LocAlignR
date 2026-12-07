# Run from the repository root using Rscript. No registry or user settings touched.
args <- commandArgs(trailingOnly=TRUE)
root <- normalizePath('.',mustWork=TRUE)
if (!file.exists('DESCRIPTION') || !dir.exists('inst/app/R')) stop('Run from the LocAlignR repository root.')
output <- if(length(args)) args[1] else file.path(root,'test_data',paste0('validation-run-',format(Sys.time(),'%Y%m%d-%H%M%S')))
if (file.exists(output)) stop('Choose a new output directory (will not overwrite existing files).')
dir.create(output,recursive=TRUE); output <- normalizePath(output)
fixtures <- normalizePath('test_data/scientific_validation')
for (p in c('XML','processx','plyr','dplyr','htmltools','openxlsx')) if(!requireNamespace(p,quietly=TRUE)) stop('Missing R package: ',p)
suppressPackageStartupMessages(library(dplyr))
app <- new.env(parent=globalenv())
for (f in c('33_operation_progress.R','00_utils.R','01_metadata.R','03_alignment_rendering.R','04_alignment_results.R','23_alignment_model.R','24_alignment_pairwise.R','25_alignment_overview.R','26_alignment_workspace.R','27_alignment_architecture.R','28_alignment_navigation.R','29_alignment_xml_reader.R','30_alignment_graphic_export.R','31_alignment_data_export.R','32_alignment_html_report.R')) {
  sys.source(file.path(root,'inst/app/R',f),envir=app)
}
source(file.path(root,'scripts/validation/validate_alignments.R'))
results <- list(); current <- 'setup'
fmt <- function(x) if(!length(x)) '<empty>' else if(length(x)>12) paste0(paste(head(x,6),collapse=','),' ... [',length(x),' values]') else paste(x,collapse=',')
check <- function(property,expected,observed) {
  ok <- isTRUE(all.equal(expected,observed,check.attributes=FALSE,tolerance=1e-10))
  results[[length(results)+1L]] <<- data.frame(program=current,property=property,expected=fmt(expected),observed=fmt(observed),status=if(ok) 'PASS' else 'FAIL')
  if(!ok) message('FAIL: ',current,' / ',property)
}
run <- function(tool,args,log) {
  bin <- unname(Sys.which(tool)); if(!nzchar(bin)) stop('Executable missing: ',tool)
  z <- processx::run(bin,args,error_on_status=FALSE,echo=FALSE)
  writeLines(c(paste(tool,paste(args,collapse=' ')),z$stdout,z$stderr),log)
  if(z$status!=0L) stop(tool,' exit ',z$status,': ',z$stderr)
  invisible(z)
}
required <- c('makeblastdb','blastp','blastn','blastx','tblastn','tblastx','diamond')
versions <- c(capture.output(sessionInfo()),paste('Fixture seed: 62026'),paste('LocAlignR source version:',read.dcf('DESCRIPTION')[1,'Version']))
for (tool in required) {
  bin <- unname(Sys.which(tool)); if(nzchar(bin)) {
    v <- processx::run(bin,if(tool=='diamond') 'version' else '-version',error_on_status=FALSE)
    versions <- c(versions,paste(tool,bin),v$stdout,v$stderr)
  } else versions <- c(versions,paste(tool,'NOT FOUND'))
}
writeLines(versions,file.path(output,'versions.txt'))
prot <- file.path(fixtures,'protein_subjects.faa'); nucl <- file.path(fixtures,'nucleotide_subjects.fna')
pdb <- file.path(output,'protein_db'); ndb <- file.path(output,'nucleotide_db'); ddb <- file.path(output,'diamond_db')
# The Windows LMDB correction is scoped to this validation process only.
if(.Platform$OS.type=='windows' && !nzchar(Sys.getenv('BLASTDB_LMDB_MAP_SIZE'))) Sys.setenv(BLASTDB_LMDB_MAP_SIZE='536870912')
setup <- list(protein=c('-in',prot,'-dbtype','prot','-out',pdb),nucleotide=c('-in',nucl,'-dbtype','nucl','-out',ndb),diamond=c('makedb','--in',prot,'--db',ddb))
for(nm in names(setup)) tryCatch({run(if(nm=='diamond') 'diamond' else 'makeblastdb',setup[[nm]],file.path(output,paste0('build-',nm,'.log')));check(paste('database',nm),TRUE,TRUE)},error=function(e) check(paste('database',nm),TRUE,conditionMessage(e)))
observed <- list()
for (aligner in c('BLAST','DIAMOND')) for (program in if(aligner=='BLAST') c('blastp','blastn','blastx','tblastn','tblastx') else c('blastp','blastx')) {
  current <- paste(aligner,program,sep='_'); message('Validating ',current)
  dir <- file.path(output,current); dir.create(dir); xml <- file.path(dir,'alignment.xml')
  tryCatch({
    query <- file.path(fixtures,if(program %in% c('blastp','tblastn')) 'protein_queries.faa' else 'nucleotide_queries.fna')
    if(aligner=='BLAST') {
      cmd <- c('-query',query,'-db',if(program %in% c('blastn','tblastn','tblastx')) ndb else pdb,'-outfmt','5','-out',xml,'-evalue','1e-8','-max_target_seqs','20','-num_threads','1')
      if(program=='blastn') cmd <- c(cmd,'-task','blastn','-dust','no')
      run(program,cmd,file.path(dir,'search.log'))
    } else run('diamond',c(program,'--query',query,'--db',ddb,'--outfmt','5','--out',xml,'--evalue','1e-8','--max-target-seqs','20','--max-hsps','10','--threads','1'),file.path(dir,'search.log'))
    ref <- reference_xml(xml); rr <- ref$records
    check('nonempty alignments',TRUE,length(rr)>0L)
    if(!length(rr)) stop('No HSPs; validation cannot proceed.')
    check('exact match observed',TRUE,any(vapply(rr,function(x) x$identity==x$alignment_length,logical(1))))
    if(aligner=='BLAST') {
      check('all input queries represented',sum(startsWith(readLines(query),'>')),ref$iterations)
      check('designated no-hit query observed',TRUE,any(grepl('^q_nohit($| )',ref$query_defs) & ref$hits_per_query==0L))
    }
    observed[[current]] <- data.frame(program=current,hsps=length(rr),iterations=ref$iterations,nohits=ref$nohits,
       gapped=sum(vapply(rr,function(x) grepl('-',x$qseq,fixed=TRUE)||grepl('-',x$hseq,fixed=TRUE),logical(1))),
       q_reverse=sum(vapply(rr,function(x)x$q_from>x$q_to,logical(1))),h_reverse=sum(vapply(rr,function(x)x$h_from>x$h_to,logical(1))),
       mismatched=sum(vapply(rr,function(x)x$identity<x$alignment_length,logical(1))),
       partial=sum(vapply(rr,function(x)abs(x$q_to-x$q_from)+1<x$query_length,logical(1))),
       q_positive_frame=sum(vapply(rr,function(x)!is.na(x$q_frame)&&x$q_frame>0,logical(1))),h_positive_frame=sum(vapply(rr,function(x)!is.na(x$h_frame)&&x$h_frame>0,logical(1))),
       q_negative_frame=sum(vapply(rr,function(x)!is.na(x$q_frame)&&x$q_frame<0,logical(1))),h_negative_frame=sum(vapply(rr,function(x)!is.na(x$h_frame)&&x$h_frame<0,logical(1))),
       multi_hsp_hits=sum(table(vapply(rr,function(x)paste(x$query_iteration,x$hit_index),character(1)))>1))
    validate_xml(xml,program,app,check,dir,ref)
    # Export the normalized document and re-read it independently.
    doc <- app$localignr_read_alignment_xml(xml); f <- file.path(dir,'exported.xml')
    XML::saveXML(doc,file=f); reread <- reference_xml(f)
    check('XML export records',ref$records,reread$records)
    # Excel uses the legacy table (rounded E-values and native query span).
    df <- app$parse_blast_xml_to_df(doc); f <- file.path(dir,'results.xlsx')
    app$build_and_save_alignment_xlsx_report(f,doc,df,app$empty_subject_meta())
    x <- openxlsx::read.xlsx(f,check.names=FALSE,sep.names=" ")
    check('Excel row count',length(rr),nrow(x))
    endpoints <- c('Query begin'='q_from','Query end'='q_to',
                   'Hit begin'='h_from','Hit end'='h_to')
    check('Excel coordinate headers',TRUE,all(names(endpoints) %in% names(x)))
    for (header in names(endpoints)) {
      check(paste('Excel',header),vapply(rr, `[[`, numeric(1), endpoints[[header]]),
            as.numeric(x[[header]]))
    }
    if(current=='BLAST_blastp') {
      current <- 'BLAST_duplicate_batch'
      f <- file.path(dir,'duplicate_batch.xml'); raw <- readLines(xml,warn=FALSE); writeLines(c(raw,raw),f)
      doubled <- ref; doubled$iterations <- 2L*ref$iterations; doubled$nohits <- 2L*ref$nohits
      doubled$records <- c(rr,lapply(rr,function(x){x$query_iteration <- x$query_iteration+ref$iterations;x}))
      validate_xml(f,program,app,check,dir,doubled,exports=FALSE)
      normalized <- app$localignr_read_alignment_xml(f)
      nums <- XML::getNodeSet(normalized,'//Iteration/Iteration_iter-num')
      check('global iteration numbering',seq_len(doubled$iterations),as.integer(vapply(nums,XML::xmlValue,character(1))))
    }
  },error=function(e) check('execution completed',TRUE,conditionMessage(e)))
}
current <- 'coverage'
if(length(observed)) {
  coverage <- do.call(rbind,observed); utils::write.table(coverage,file.path(output,'case_coverage.tsv'),sep='\t',row.names=FALSE)
  check('seven program executions observed',7L,nrow(coverage))
  check('mismatch or gap observed',TRUE,any(coverage$mismatched>0))
  check('partial native query coverage observed',TRUE,any(coverage$partial>0))
  check('positive translated query frame observed',TRUE,any(coverage$program %in% c('BLAST_blastx','BLAST_tblastx','DIAMOND_blastx') & coverage$q_positive_frame>0))
  check('positive translated subject frame observed',TRUE,any(coverage$program %in% c('BLAST_tblastn','BLAST_tblastx') & coverage$h_positive_frame>0))
  check('gapped HSP observed',TRUE,any(coverage$gapped>0))
  check('multiple HSP hit observed',TRUE,any(coverage$multi_hsp_hits>0))
  check('reverse nucleotide HSP observed',TRUE,any(coverage$program=='BLAST_blastn' & (coverage$q_reverse+coverage$h_reverse)>0))
  check('negative translated query frame observed',TRUE,any(coverage$program %in% c('BLAST_blastx','BLAST_tblastx','DIAMOND_blastx') & coverage$q_negative_frame>0))
  check('negative translated subject frame observed',TRUE,any(coverage$program %in% c('BLAST_tblastn','BLAST_tblastx') & coverage$h_negative_frame>0))
} else check('program coverage',7L,0L)
res <- do.call(rbind,results); utils::write.table(res,file.path(output,'validation.tsv'),sep='\t',row.names=FALSE,quote=TRUE)
summary <- capture.output(print(with(res,table(program,status))))
writeLines(c(summary,paste('Output:',output)),file.path(output,'summary.txt')); cat(paste(summary,collapse='\n'),'\n',output,'\n')
if(any(res$status=='FAIL')) quit(status=1L)
