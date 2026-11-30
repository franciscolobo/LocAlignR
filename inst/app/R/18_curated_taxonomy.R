# Shared installer backend; no side effects on source. Run with the app closed.
localignr_curated_install <- function(manifest, root, registry, archive = NULL,
                                       taxonomy_dir = NULL, db_id = "uniprot_sprot") {
  scalar <- function(x) is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
  safe <- function(x) scalar(x) && grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*$", x)
  require_ok <- function(ok, msg) if (!isTRUE(ok)) stop(msg, call. = FALSE)
  m <- jsonlite::read_json(manifest)
  require_ok(identical(m$schema_version, "1.1"), "Expected manifest schema 1.1")
  matches <- Filter(function(d) identical(d$id, db_id), m$databases)
  require_ok(length(matches) == 1L, "Unknown or duplicate database ID")
  d <- matches[[1]]; p <- d$post_download; f <- d$files[[1]]
  require_ok(length(d$files) == 1L && identical(f$kind, "archive") &&
    identical(p$extract$type, "tar.gz") && identical(d$molecule, "protein") &&
    identical(p$register$type, "prot") && isTRUE(d$taxonomy$enabled) &&
    identical(d$taxonomy$provider, "NCBI"), "Unsupported curated database specification")
  require_ok(all(vapply(list(d$id,d$version,f$filename,p$register$name), safe, FALSE)) &&
    scalar(f$url) && startsWith(f$url,"https://") && scalar(f$sha256) &&
    grepl("^[a-fA-Fa-f0-9]{64}$",f$sha256) && endsWith(f$filename,".tar.gz"), "Invalid manifest fields")
  ops <- p$format_options
  engines <- vapply(ops, `[[`, "", "tool")
  require_ok(length(ops)==2L && setequal(engines,c("makeblastdb","diamond")), "Expected two indexing operations")
  b <- ops[[match("makeblastdb",engines)]]; di <- ops[[match("diamond",engines)]]
  expected <- c(b$input,p$register$metadata_path,b$taxid_map,di$taxid_map)
  require_ok(length(expected)==4L && !anyDuplicated(expected) && all(vapply(as.list(expected),safe,FALSE)) &&
    identical(b$input,di$input) && identical(b$taxid_map,d$taxonomy$blast_taxid_map) &&
    identical(di$taxid_map,d$taxonomy$diamond_taxid_map) &&
    setequal(unlist(p$extract$outputs),expected) && length(p$extract$outputs)==4L, "Inconsistent archive specification")
  tools <- vapply(c(makeblastdb="LOCALIGN_MAKEBLASTDB",blastdbcmd="LOCALIGN_BLASTDBCMD",diamond="LOCALIGN_DIAMOND"),
    identity, "")
  bins <- setNames(vapply(names(tools), function(n) LocAlignR::localignr_find_tool(n,tools[[n]]), ""),names(tools))
  require_ok(all(nzchar(bins)), "BLAST, blastdbcmd and DIAMOND must be installed")
  dir.create(root,recursive=TRUE,showWarnings=FALSE)
  root <- normalizePath(root,winslash="/",mustWork=TRUE)
  destination <- file.path(root,paste0(d$id,"-",d$version))
  require_ok(!file.exists(destination), paste("Destination already exists:",destination))
  dir.create(dirname(registry),recursive=TRUE,showWarnings=FALSE)
  registry <- file.path(normalizePath(dirname(registry),winslash="/",mustWork=TRUE),basename(registry))
  lock <- paste0(registry,".curated-lock")
  require_ok(dir.create(lock,showWarnings=FALSE), "Another curated installation may be running; inspect registry lock")
  on.exit(unlink(lock,recursive=TRUE),add=TRUE)
  read_registry <- function() {
    x <- if (file.exists(registry)) yaml::read_yaml(registry) else list()
    if (is.null(x)) x <- list()
    require_ok(is.list(x) && (!length(x) || (!is.null(names(x)) && all(nzchar(names(x))) &&
      !anyDuplicated(names(x)) && all(vapply(x,is.list,FALSE)))), "Invalid registry; refusing to overwrite")
    x
  }
  initial <- read_registry()
  initial_hash <- if(file.exists(registry)) localignr_taxonomy_sha256(registry) else NULL
  keys <- paste0(p$register$name,c("_blast","_diamond"))
  for (key in intersect(keys,names(initial))) require_ok(identical(initial[[key]]$source,"curated"),paste("Refusing to replace user database:",key))
  stage <- tempfile(".curated-stage-",tmpdir=root)
  require_ok(dir.create(stage),"Cannot create staging directory")
  published <- FALSE; registered <- FALSE
  on.exit({unlink(stage,recursive=TRUE); if(published && !registered) unlink(destination,recursive=TRUE)},add=TRUE)
  if (is.null(archive)) {
    archive <- file.path(stage,f$filename)
    old <- options(timeout=max(1200,getOption("timeout",60))); on.exit(options(old),add=TRUE)
    message("Downloading ",f$url)
    require_ok(utils::download.file(f$url,archive,mode="wb",method="libcurl")==0L,"Archive download failed")
  } else archive <- normalizePath(archive,winslash="/",mustWork=TRUE)
  require_ok(identical(localignr_taxonomy_sha256(archive),tolower(f$sha256)),"Archive SHA256 mismatch")
  members <- utils::untar(archive,list=TRUE,tar="internal")
  clean <- sub("^\\./","",members)
  folder <- sub("\\.tar\\.gz$","",f$filename)
  dirs <- clean %in% c("",".",folder,paste0(folder,"/"))
  files <- clean[!dirs]
  require_ok(!anyDuplicated(files) && (setequal(files,expected) || setequal(files,paste0(folder,"/",expected))),"Unexpected archive layout")
  # Archive is pinned by SHA256; extract only explicitly expected members.
  unpack <- file.path(stage,"unpack"); dir.create(unpack)
  utils::untar(archive,files=members[!dirs],exdir=unpack,tar="internal")
  src <- if(setequal(files,expected)) unpack else file.path(unpack,folder)
  paths <- file.path(src,expected)
  require_ok(all(file.exists(paths)) && !any(dir.exists(paths)) && all(file.info(paths)$size>0) &&
    all(!nzchar(Sys.readlink(paths)) | is.na(Sys.readlink(paths))),"Missing or invalid extracted files")
  output <- file.path(stage,"output"); dir.create(output)
  require_ok(all(file.copy(paths,output)),"Could not stage database files")
  unlink(unpack,recursive=TRUE)
  fasta <- file.path(output,b$input)
  h <- localignr_taxonomy_fasta_headers(fasta)
  require_ok(all(grepl("^(sp|tr)\\|[^|[:space:]]+\\|[^|[:space:]]+$",h$id)) &&
    all(grepl("[[:space:]]OX=[1-9][0-9]*([[:space:]]|$)",h$header)),"Invalid UniProt FASTA headers")
  ids <- sub("^.*[[:space:]]OX=([0-9]+)([[:space:]].*)?$","\\1",h$header)
  acc <- sub("^[^|]+\\|([^|]+)\\|.*$","\\1",h$id)
  read_tsv <- function(path,header=TRUE) utils::read.delim(path,header=header,quote="",comment.char="",colClasses="character",check.names=FALSE,na.strings=NULL,row.names=NULL,fill=FALSE)
  bm <- read_tsv(file.path(output,b$taxid_map),FALSE)
  # Accept an optional canonical header; native BLAST map below is headerless.
  if (ncol(bm) == 2L && nrow(bm) > 0L &&
      identical(tolower(trimws(as.character(unlist(bm[1L, ])))), c("id", "taxid"))) {
    bm <- bm[-1L, , drop = FALSE]
    rownames(bm) <- NULL
  }
  dm <- read_tsv(file.path(output,di$taxid_map))
  meta <- read_tsv(file.path(output,p$register$metadata_path))
  require_ok(ncol(bm) == 2L, "BLAST taxonomy map must contain exactly two columns")
  require_ok(!anyDuplicated(bm[[1]]), "BLAST taxonomy map contains duplicated sequence identifiers")
  require_ok(setequal(bm[[1]], h$id), "BLAST taxonomy map and FASTA contain different sequence identifiers")
  require_ok(identical(bm[[2]][match(h$id, bm[[1]])], ids), "BLAST taxonomy map and FASTA contain different TaxID assignments")
  require_ok(identical(names(dm),c("accession","accession.version","taxid","gi")) &&
    !anyDuplicated(dm$accession) && setequal(dm$accession,acc) && identical(dm$taxid[match(acc,dm$accession)],ids),"DIAMOND map disagrees with FASTA")
  require_ok(all(c("id","taxid") %in% names(meta)) && !anyDuplicated(meta$id) && setequal(meta$id,h$id) && identical(meta$taxid[match(h$id,meta$id)],ids),"Metadata disagrees with FASTA")
  if(is.null(taxonomy_dir)) taxonomy_dir <- localignr_taxonomy_ensure()
  require_ok(localignr_taxonomy_validate(taxonomy_dir),"Invalid taxonomy snapshot")
  taxonomy_dir <- normalizePath(taxonomy_dir,winslash="/",mustWork=TRUE)
  resolved <- localignr_taxonomy_resolve_ids(ids, taxonomy_dir, strict = FALSE)
  mapped <- !is.na(resolved)
  n_total <- length(resolved)
  n_mapped <- sum(mapped)
  n_unresolved <- sum(!mapped)
  n_merged <- sum(ids[mapped] != resolved[mapped])
  coverage <- 100 * n_mapped / n_total
  require_ok(n_mapped > 0L, "No sequences could be assigned valid taxonomy IDs")
  message("Taxonomy coverage:")
  message("  Total sequences: ", n_total)
  message("  Mapped sequences: ", n_mapped)
  message("  Merged TaxIDs resolved: ", n_merged)
  message("  Unresolved sequences: ", n_unresolved)
  message("  Coverage: ", sprintf("%.4f%%", coverage))

  # Keep every sequence in the FASTA; omit only unresolved mapping rows.
  canonical <- data.frame(id = h$id[mapped], taxid = resolved[mapped], stringsAsFactors = FALSE)
  utils::write.table(canonical, file.path(output, "sequence_taxid.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
  utils::write.table(canonical, file.path(output, "blast_taxid_map.tsv"), sep = "\t", quote = FALSE, row.names = FALSE, col.names = FALSE)
  utils::write.table(data.frame(accession = h$id[mapped], accession.version = h$id[mapped],
    taxid = resolved[mapped], gi = "0"), file.path(output, "diamond_taxid_map.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)

  if (n_unresolved > 0L) {
    deleted_ids <- trimws(sub("\\|.*$", "", readLines(file.path(taxonomy_dir, "delnodes.dmp"), warn = FALSE)))
    unresolved <- data.frame(id = h$id[!mapped], original_taxid = ids[!mapped],
      reason = ifelse(ids[!mapped] %in% deleted_ids, "deleted", "unknown"), stringsAsFactors = FALSE)
    if ("organism" %in% names(meta)) unresolved$organism <- meta$organism[match(unresolved$id, meta$id)]
    utils::write.table(unresolved, file.path(output, "unresolved_taxids.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
  }
  run <- function(tool,args) {
    message("Running ",tool)
    r <- processx::run(bins[[tool]],args,wd=output,error_on_status=FALSE,timeout=7200,echo=FALSE)
    require_ok(r$status==0L,paste(tool,"failed:",r$stderr,r$stdout))
    r
  }
  base <- p$register$name
  run("makeblastdb",c("-in",b$input,"-dbtype","prot","-out",base,"-title",d$display_name,"-parse_seqids","-blastdb_version","5","-taxid_map","blast_taxid_map.tsv"))
  check <- run("blastdbcmd",c("-db",base,"-entry","all","-outfmt","%T"))
  indexed <- trimws(strsplit(check$stdout,"\n",fixed=TRUE)[[1]])
  expected_blast <- resolved
  expected_blast[!mapped] <- "0"
  require_ok(identical(sort(indexed[nzchar(indexed)]), sort(expected_blast)),
    "BLAST taxonomy counts differ from expected assignments")
  r <- run("diamond",c("makedb","--in",di$input,"--db",base,"--no-parse-seqids","--taxonmap","diamond_taxid_map.tsv","--taxonnodes",file.path(taxonomy_dir,"nodes.dmp"),"--taxonnames",file.path(taxonomy_dir,"names.dmp")))
  localignr_taxonomy_validate_diamond_log(r$stdout,r$stderr,n_mapped)
  require_ok(file.exists(file.path(output,paste0(base,".dmnd"))),"Missing DIAMOND index")
  jsonlite::write_json(list(database=d$id,version=d$version,archive_sha256=f$sha256,archive_url=f$url,taxonomy_snapshot=basename(taxonomy_dir),sequence_count=n_total,merged_assignments=n_merged,
    taxonomy_coverage=list(total_sequences=n_total,directly_mapped=n_mapped-n_merged,
      merged_taxid_resolved=n_merged,mapped_sequences=n_mapped,unresolved_sequences=n_unresolved,coverage_percent=coverage)),file.path(output,"provisioning.json"),auto_unbox=TRUE,pretty=TRUE)
  require_ok(!file.exists(destination) && file.rename(output,destination),"Cannot publish database directory")
  published <- TRUE
  current_hash <- if(file.exists(registry)) localignr_taxonomy_sha256(registry) else NULL
  require_ok(identical(current_hash,initial_hash),"Registry changed during installation; retry with LocAlignR closed")
  x <- initial
  for (engine in c("blast","diamond")) {
    key <- paste0(base,"_",engine)
    x[[key]] <- list(path=file.path(destination,if(engine=="blast") base else paste0(base,".dmnd")),type="prot",backend=engine,title=d$display_name,source="curated",created=as.character(Sys.Date()),version=d$version,metadata_path=file.path(destination,p$register$metadata_path),has_metadata=TRUE,has_taxonomy=TRUE,taxonomy_source="NCBI",taxonomy_dir=taxonomy_dir,taxonomy_snapshot=basename(taxonomy_dir),taxonomy_map_path=file.path(destination,"sequence_taxid.tsv"))
  }
  tmp <- tempfile("registry-",tmpdir=dirname(registry)); on.exit(unlink(tmp),add=TRUE)
  yaml::write_yaml(x,tmp)
  require_ok(identical(yaml::read_yaml(tmp),x),"Registry round-trip failed")
  if(file.exists(registry)) {
    backup <- tempfile("user_dbs-backup-",tmpdir=dirname(registry),fileext=".yml")
    require_ok(file.copy(registry,backup),"Cannot back up registry")
    message("Registry backup: ",backup)
  }
  # Fail without replacing the old registry if atomic rename is unavailable.
  require_ok(file.rename(tmp,registry),"Registry replacement failed; original retained")
  registered <- TRUE
  message("PASS: curated BLAST and DIAMOND databases registered in ",registry)
  invisible(destination)
}
