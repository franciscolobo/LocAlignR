# Windows-only adapter for LocAlignR 0.4.0.
# Keep v0.2.1 direct indexing in Inno Setup. R only prepares inputs and validates/registers outputs.
# Derived from the validated 18_curated_taxonomy.R supplied by the user.
args <- commandArgs(trailingOnly=TRUE)
stopifnot(length(args)>=1L, packageVersion("LocAlignR")==package_version("0.4.0"))
pkg <- system.file(package="LocAlignR",mustWork=TRUE)
manifest <- file.path(pkg,"extdata","db_manifest-taxonomy.json")
registry <- file.path(tools::R_user_dir("LocAlignR","config"),"user_dbs.yml")
local({
  for (f in c("19_taxonomy_duckdb.R","20_taxonomy_composition.R","13_taxonomy.R","14_taxonomy_build.R"))
    sys.source(file.path(pkg,"app","R",f),envir=environment())
  # Installer-scoped retry for Windows Schannel revocation-service failures.
  # Keep normal TLS validation; never use --insecure or --ssl-no-revoke.
  strict_download <- localignr_download_https
  localignr_download_https <- function(url, dest, timeout = 1200, quiet = FALSE) {
    tryCatch(strict_download(url, dest, timeout = timeout, quiet = quiet),
      error = function(e) {
        if (.Platform$OS.type != "windows" ||
            !grepl("CRYPT_E_NO_REVOCATION_CHECK|0x80092012", conditionMessage(e), ignore.case = TRUE)) stop(e)
        stopifnot(length(url) == 1L, startsWith(url, "https://"), !file.exists(dest))
        native <- file.path(Sys.getenv("SystemRoot", "C:/Windows"), "System32", "curl.exe")
        stopifnot(file.exists(native))
        partial <- tempfile(".download-", tmpdir = dirname(dest))
        on.exit(unlink(partial), add = TRUE)
        message("Retrying with Schannel revocation best effort (certificate and hostname validation retained): ", url)
        result <- processx::run(native, c("-q", "--fail", "--location", "--silent", "--show-error",
          "--ssl-revoke-best-effort", "--proto", "=https", "--proto-redir", "=https",
          "--connect-timeout", "30", "--max-time", as.character(timeout),
          "--output", partial, "--", url), timeout = timeout + 30,
          error_on_status = FALSE)
        if (result$status != 0L || !file.exists(partial) || !isTRUE(file.info(partial)$size > 0))
          stop("Windows HTTPS retry failed: ", url, "\n", result$stderr, call. = FALSE)
        if (!file.rename(partial, dest)) stop("Cannot publish download: ", dest)
        invisible(dest)
      })
  }
  # UTF-8 BOM lets Inno read non-ASCII Windows user paths without ANSI conversion.
  write_plan <- function(x,path) {
    stopifnot(all(nzchar(x)), !any(grepl("[\\r\\n\"]",x,perl=TRUE)))
    con <- file(path,"wb"); on.exit(close(con))
    writeBin(as.raw(c(239,187,191)),con)
    writeBin(charToRaw(enc2utf8(paste0(paste(x,collapse="\r\n"),"\r\n"))),con)
  }
  # Both R phases own their lock only while running. Native indexing occurs
  # between phases; the existing registry hash check detects intervening edits.
  # SetupMutex serializes this installer. Do not remove an active or ambiguous
  # lock from another R session or older installer.
  lock_contents <- function(path) list.files(path, all.files=TRUE, no..=TRUE)
  acquire_registry_lock <- function(registry) {
    lock <- paste0(registry,".curated-lock")
    owner_path <- file.path(lock,"owner.rds")
    fail <- function(reason) stop("Cannot acquire curated registry lock: ",reason,
      ". Close LocAlignR and other provisioning sessions and retry.",call.=FALSE)
    stopifnot(requireNamespace("ps",quietly=TRUE))
    self <- ps::ps_handle()
    owner <- list(pid=as.integer(Sys.getpid()), started=ps::ps_create_time(self))
    if (!dir.create(lock,showWarnings=FALSE)) {
      if (!dir.exists(lock)) fail("lock path cannot be created")
      contents <- lock_contents(lock)
      if (identical(contents,"owner.rds")) {
        previous <- tryCatch(readRDS(owner_path),error=function(e) NULL)
        if (!is.list(previous) || length(previous$pid)!=1L ||
            !is.numeric(previous$pid) || !is.finite(previous$pid) || previous$pid<=0 ||
            length(previous$started)!=1L || !inherits(previous$started,"POSIXct") ||
            !is.finite(as.numeric(previous$started))) fail("unreadable owner information")
        # A PID alone is not sufficient: Windows may recycle process IDs.
        alive <- tryCatch({
          if (!(previous$pid %in% ps::ps_pids())) FALSE else
            ps::ps_is_running(ps::ps_handle(as.integer(previous$pid),time=previous$started))
        },error=function(e) NA)
        if (!identical(alive,FALSE)) fail("owner is active or its status is unknown")
        if (!identical(lock_contents(lock),contents) ||
            !identical(tryCatch(readRDS(owner_path),error=function(e) NULL),previous))
          fail("owner changed during recovery")
      } else if (!length(contents)) {
        # Legacy releases did not record an owner. Only recover an old empty
        # directory when no other recognizable R host is running. A recent or
        # ambiguous lock is deliberately not removed.
        legacy_mtime <- file.info(lock)$mtime
        age <- as.numeric(difftime(Sys.time(),legacy_mtime,units="secs"))
        if (!is.finite(age) || age<60) fail("recent empty lock with unknown owner")
        ancestors <- Sys.getpid()
        h <- self
        repeat {
          pid <- tryCatch(ps::ps_ppid(h),error=function(e) NA_integer_)
          if (length(pid)!=1L || is.na(pid) || pid<=0 || pid %in% ancestors) break
          ancestors <- c(ancestors,pid)
          h <- tryCatch(ps::ps_handle(pid),error=function(e) NULL)
          if (is.null(h)) break
        }
        procs <- tryCatch(ps::ps(),error=function(e) NULL)
        if (is.null(procs) || !all(c("pid","name") %in% names(procs)))
          fail("cannot inspect legacy lock ownership")
        r_hosts <- grepl("^(r|rscript|rterm|rgui|rstudio|rsession(-utf8)?|radian|rserver)([.]exe)?$",
                         procs$name,ignore.case=TRUE)
        if (any(r_hosts & !(procs$pid %in% ancestors),na.rm=TRUE))
          fail("legacy lock has no owner record and another R host is running")
        if (length(lock_contents(lock)) ||
            !identical(file.info(lock)$mtime,legacy_mtime)) {
          fail("legacy lock changed during recovery")
        }
      } else fail("unexpected files in lock directory")
      # Move the verified stale lock aside before claiming the canonical name.
      # Never recursively delete the live registry path or any database files.
      retired <- tempfile(".curated-lock-stale-",tmpdir=dirname(lock))
      if (!file.rename(lock,retired)) fail("cannot retire stale lock")
      unlink(retired,recursive=TRUE)
      message("Recovered stale curated registry lock: ",lock)
      if (!dir.create(lock,showWarnings=FALSE)) fail("another process acquired the lock")
    }
    written <- FALSE
    on.exit(if (!written) unlink(lock,recursive=TRUE),add=TRUE)
    saveRDS(owner,owner_path)
    written <- TRUE
    list(path=lock,owner=owner)
  }
  release_registry_lock <- function(handle) {
    path <- handle$path
    if (identical(lock_contents(path),"owner.rds") &&
        identical(tryCatch(readRDS(file.path(path,"owner.rds")),error=function(e) NULL),handle$owner)) {
      if (unlink(path,recursive=TRUE)!=0L) warning("Could not release curated registry lock: ",path)
    } else warning("Curated registry lock ownership changed; leaving it untouched: ",path)
    invisible(NULL)
  }
  prepare <- function(manifest,root,registry,archive,state,plan,taxonomy_dir=NULL,db_id="uniprot_sprot") {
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
  if (file.exists(destination)) {
    root <- tempfile("reinstall-", tmpdir=root)
    require_ok(dir.create(root), "Cannot create replacement directory")
    destination <- file.path(root,paste0(d$id,"-",d$version))
  }
  dir.create(dirname(registry),recursive=TRUE,showWarnings=FALSE)
  registry <- file.path(normalizePath(dirname(registry),winslash="/",mustWork=TRUE),basename(registry))
  lock_handle <- acquire_registry_lock(registry)
  on.exit(release_registry_lock(lock_handle),add=TRUE)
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
  prepared <- FALSE
  on.exit(if (!prepared) unlink(stage,recursive=TRUE),add=TRUE)
  archive <- normalizePath(archive,winslash="/",mustWork=TRUE)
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
  base <- p$register$name
  # Save only the values needed by finalization. No R session remains during indexing.
  context <- list(d=d,p=p,f=f,bins=bins,registry=registry,initial=initial,initial_hash=initial_hash,
    stage=stage,output=output,destination=destination,taxonomy_dir=taxonomy_dir,resolved=resolved,
    mapped=mapped,n_total=n_total,n_mapped=n_mapped,n_unresolved=n_unresolved,n_merged=n_merged,coverage=coverage)
  saveRDS(context,state)
  write_plan(c(file.path(output,b$input),file.path(output,base),d$display_name,
    file.path(output,"blast_taxid_map.tsv"),file.path(output,"diamond_taxid_map.tsv"),
    file.path(taxonomy_dir,"nodes.dmp"),file.path(taxonomy_dir,"names.dmp")),plan)
  prepared <- TRUE
  message("PASS: taxonomy inputs prepared in ",output)
  }
  finish <- function(state,diamond_log) {
    context <- readRDS(state)
    list2env(context,envir=environment())
    require_ok <- function(ok,msg) if (!isTRUE(ok)) stop(msg,call.=FALSE)
    lock_handle <- acquire_registry_lock(registry)
    on.exit(release_registry_lock(lock_handle),add=TRUE)
    published <- FALSE; registered <- FALSE
    on.exit({if(registered) unlink(stage,recursive=TRUE); if(published && !registered) unlink(destination,recursive=TRUE)},add=TRUE)
    current_hash <- if(file.exists(registry)) localignr_taxonomy_sha256(registry) else NULL
    require_ok(identical(current_hash,initial_hash),"Registry changed during installation; retry with LocAlignR closed")
  run <- function(tool,args) {
    message("Running ",tool)
    r <- processx::run(bins[[tool]],args,wd=output,error_on_status=FALSE,timeout=7200,echo=FALSE)
    require_ok(r$status==0L,paste(tool,"failed, exit status",r$status,":",r$stderr,r$stdout))
    r
  }
  base <- p$register$name
  check <- run("blastdbcmd",c("-db",base,"-entry","all","-outfmt","%T"))
  indexed <- trimws(strsplit(check$stdout,"\n",fixed=TRUE)[[1]])
  expected_blast <- resolved
  expected_blast[!mapped] <- "0"
  require_ok(identical(sort(indexed[nzchar(indexed)]), sort(expected_blast)),
    "BLAST taxonomy counts differ from expected assignments")
  localignr_taxonomy_validate_diamond_log(paste(readLines(diamond_log,warn=FALSE),collapse="\n"),"",n_mapped)
  require_ok(file.exists(file.path(output,paste0(base,".dmnd"))),"Missing DIAMOND index")
  jsonlite::write_json(list(database=d$id,version=d$version,archive_sha256=f$sha256,archive_url=f$url,taxonomy_snapshot=basename(taxonomy_dir),sequence_count=n_total,merged_assignments=n_merged,
    taxonomy_coverage=list(total_sequences=n_total,directly_mapped=n_mapped-n_merged,
      merged_taxid_resolved=n_merged,mapped_sequences=n_mapped,unresolved_sequences=n_unresolved,coverage_percent=coverage)),file.path(output,"provisioning.json"),auto_unbox=TRUE,pretty=TRUE)
  localignr_composition_build(file.path(output,"sequence_taxid.tsv"), taxonomy_dir, n_total)
  comp <- localignr_composition_connect(file.path(output,"sequence_taxid.tsv"),taxonomy_dir,verify_map=TRUE)
  tryCatch(require_ok(comp$metadata$mapped_sequences==n_mapped,"Composition count mismatch"),
    finally=DBI::dbDisconnect(comp$con,shutdown=TRUE))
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
  if (identical(args[[1]],"plan")) {
    stopifnot(length(args)==2L)
    m <- jsonlite::read_json(manifest)
    entries <- Filter(function(d) identical(d$id,"uniprot_sprot"),m$databases)
    stopifnot(identical(m$schema_version,"1.1"),length(entries)==1L,length(entries[[1]]$files)==1L)
    f <- entries[[1]]$files[[1]]
    stopifnot(startsWith(f$url,"https://"),grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*[.]tar[.]gz$",f$filename),
      grepl("^[A-Fa-f0-9]{64}$",f$sha256))
    write_plan(c(f$url,f$filename,f$sha256),args[[2]])
  } else if (identical(args[[1]],"prepare")) {
    stopifnot(length(args)==5L)
    prepare(manifest,args[[2]],registry,args[[3]],args[[4]],args[[5]])
  } else if (identical(args[[1]],"finish")) {
    stopifnot(length(args)==3L)
    finish(args[[2]],args[[3]])
  } else stop("Unknown installer operation")
})
