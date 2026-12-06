# Persistent, database-specific observed taxonomy. No work on source().
localignr_composition_path <- function(map_path) {
  paste0(tools::file_path_sans_ext(map_path), '.composition.duckdb')
}
localignr_composition_schema <- '1'

# Count each sequence exactly once at its assigned node, then propagate to root.
# Species counts count represented species-ranked nodes in the induced subtree;
# a strain subtree below its species has zero species-ranked nodes.
localignr_composition_counts <- function(taxids, index) {
  direct <- table(taxids)
  if (!length(direct)) stop('Cannot summarize an empty taxonomy mapping.')
  ids <- names(direct)
  # Chunk the seed lists to avoid huge SQL expressions for large databases.
  chunks <- split(ids, ceiling(seq_along(ids) / 5000L))
  nodes <- unique(do.call(rbind, lapply(chunks, function(x) {
    s <- localignr_taxonomy_db_subset(x, index)
    if (!identical(unname(s$resolved), unname(x)))
      stop('Canonical map contains obsolete or unresolved TaxIDs.')
    s$nodes[, c('id','parent','rank','name'), drop=FALSE]
  })))
  rownames(nodes) <- NULL
  if (anyDuplicated(nodes$id)) stop('Conflicting taxonomy nodes.')
  n <- nrow(nodes); root <- which(nodes$id == '1' & nodes$parent == '1')
  parent <- match(nodes$parent, nodes$id)
  if (length(root) != 1L || anyNA(parent)) stop('Incomplete observed hierarchy.')
  parent[root] <- NA_integer_
  child <- tabulate(parent[!is.na(parent)], nbins=n)
  remaining <- child
  counts <- as.numeric(direct[match(nodes$id, ids)])
  counts[is.na(counts)] <- 0
  seqs <- counts; taxa <- as.numeric(counts > 0)
  species <- as.numeric(nodes$rank == 'species')
  tips <- as.numeric(child == 0L)
  queue <- integer(n); leaves <- which(child == 0L)
  tail <- length(leaves); queue[seq_len(tail)] <- leaves; head <- 1L
  while (head <= tail) {
    i <- queue[head]; head <- head + 1L; p <- parent[i]
    if (!is.na(p)) {
      seqs[p] <- seqs[p] + seqs[i]; taxa[p] <- taxa[p] + taxa[i]
      species[p] <- species[p] + species[i]; tips[p] <- tips[p] + tips[i]
      remaining[p] <- remaining[p] - 1L
      if (remaining[p] == 0L) { tail <- tail + 1L; queue[tail] <- p }
    }
  }
  if (tail != n || seqs[root] != length(taxids) || taxa[root] != length(ids))
    stop('Observed hierarchy count validation failed.')
  data.frame(taxid=nodes$id, parent_taxid=nodes$parent, name=nodes$name, rank=nodes$rank,
    direct_sequence_count=counts, subtree_sequence_count=seqs,
    observed_species_count=species, observed_taxid_count=taxa, observed_tip_count=tips,
    stringsAsFactors=FALSE)
}

# A read-only connection, without reading or hashing the complete map on startup.
# Explicit maintenance/build checks the map fingerprint; maps are immutable inputs.
localignr_composition_connect <- function(map_path, taxonomy_dir, verify_map=FALSE,
                                          path=localignr_composition_path(map_path)) {
  if (!file.exists(path)) stop('Composition missing; run prepare_taxonomy_composition.R.')
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir=path, read_only=TRUE)
  ok <- FALSE
  on.exit(if (!ok) DBI::dbDisconnect(con, shutdown=TRUE))
  m <- DBI::dbGetQuery(con, 'SELECT * FROM composition_metadata')
  if (nrow(m) != 1L || !identical(m$schema_version, localignr_composition_schema) ||
      !identical(m$taxonomy_fingerprint, localignr_taxonomy_db_fingerprint(taxonomy_dir)))
    stop('Composition schema or taxonomy snapshot mismatch.')
  if (verify_map && !identical(m$map_sha256, localignr_taxonomy_sha256(map_path)))
    stop('Composition mapping checksum mismatch; regenerate the sidecar explicitly.')
  root <- DBI::dbGetQuery(con, "SELECT * FROM composition WHERE taxid='1'")
  if (nrow(root)!=1L || root$subtree_sequence_count != m$mapped_sequences ||
      m$total_sequences != m$mapped_sequences + m$unresolved_sequences)
    stop('Invalid composition totals.')
  ok <- TRUE
  list(con=con, metadata=m)
}

localignr_composition_build <- function(map_path, taxonomy_dir, total_sequences) {
  if (length(total_sequences)!=1L || !is.numeric(total_sequences) ||
      !is.finite(total_sequences) || total_sequences<1 || total_sequences!=floor(total_sequences))
    stop('Expected a positive total sequence count.')
  dest <- localignr_composition_path(map_path)
  lock <- paste0(dest, '.build-lock')
  if (!dir.create(lock, showWarnings=FALSE)) stop('Composition build locked: ', lock)
  on.exit(unlink(lock, recursive=TRUE), add=TRUE)
  if (file.exists(dest)) {
    old <- localignr_composition_connect(map_path, taxonomy_dir, verify_map=TRUE)
    on.exit(localignr_taxonomy_db_close(old), add=TRUE)
    if (old$metadata$total_sequences != total_sequences) stop('Composition total sequence count mismatch.')
    return(invisible(dest))
  }
  hash <- localignr_taxonomy_sha256(map_path)
  mapping <- localignr_taxonomy_read_map(map_path)
  mapped <- nrow(mapping)
  if (!mapped || mapped>total_sequences) stop('Invalid mapped sequence count.')
  index <- localignr_taxonomy_db_connect(taxonomy_dir)
  on.exit(localignr_taxonomy_db_close(index), add=TRUE)
  message('Building observed taxonomy composition: ', dest)
  counts <- localignr_composition_counts(mapping$taxid, index)
  if (!identical(hash, localignr_taxonomy_sha256(map_path))) stop('Mapping changed during composition build.')
  stage <- tempfile('.composition-', tmpdir=dirname(dest), fileext='.duckdb')
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir=stage)
  on.exit({if (DBI::dbIsValid(con)) DBI::dbDisconnect(con, shutdown=TRUE);
           unlink(c(stage,paste0(stage,'.wal'),paste0(stage,'.tmp')), recursive=TRUE)}, add=TRUE)
  DBI::dbWriteTable(con, 'composition', counts)
  DBI::dbExecute(con, 'CREATE UNIQUE INDEX composition_taxid ON composition(taxid)')
  DBI::dbExecute(con, 'CREATE INDEX composition_parent ON composition(parent_taxid)')
  DBI::dbWriteTable(con, 'composition_metadata', data.frame(
    schema_version=localignr_composition_schema,
    taxonomy_fingerprint=localignr_taxonomy_db_fingerprint(taxonomy_dir), map_sha256=hash,
    total_sequences=as.numeric(total_sequences), mapped_sequences=as.numeric(mapped),
    unresolved_sequences=as.numeric(total_sequences-mapped), coverage_percent=100*mapped/total_sequences,
    built_utc=format(Sys.time(), tz='UTC', usetz=TRUE)))
  DBI::dbDisconnect(con, shutdown=TRUE)
  check <- localignr_composition_connect(map_path,taxonomy_dir,verify_map=TRUE,path=stage)
  localignr_taxonomy_db_close(check)
  if (file.exists(dest) || !file.rename(stage,dest)) stop('Cannot publish composition database.')
  invisible(dest)
}

# Query observed candidates and counts; no reference taxonomy scan is necessary.
localignr_composition_get <- function(composition, ids=NULL) {
  con <- composition$con
  where <- if (is.null(ids)) '' else paste0(' WHERE taxid IN (',localignr_taxonomy_sql_ids(con,ids),')')
  DBI::dbGetQuery(con, paste0('SELECT * FROM composition',where,' ORDER BY taxid'))
}

# Existing curated installations record total sequences including unresolved ones.
# Custom databases from phase 2 require complete coverage by construction.
localignr_composition_registered_total <- function(entry) {
  map <- entry$taxonomy_map_path
  mapped <- nrow(localignr_taxonomy_read_map(map))
  if (identical(entry$source,'curated')) {
    p <- jsonlite::read_json(file.path(dirname(map),'provisioning.json'))
    if (!identical(p$taxonomy_snapshot, basename(entry$taxonomy_dir)) ||
        !isTRUE(p$taxonomy_coverage$mapped_sequences == mapped) ||
        !isTRUE(p$sequence_count == mapped + p$taxonomy_coverage$unresolved_sequences))
      stop('Curated provisioning provenance does not agree with the mapping.')
    return(p$sequence_count)
  }
  if (!identical(entry$source,'user')) stop('Unknown database provenance; total sequence count must be supplied explicitly.')
  mapped
}
