# Persistent NCBI scaffold, inspired by TaxonSampling's nodes/parent/count schema.
# This module never builds or downloads anything on source() or connect().
localignr_taxonomy_db_path <- function(directory) file.path(directory, 'taxonomy.duckdb')
localignr_taxonomy_db_schema <- '1'

localignr_taxonomy_db_fingerprint <- function(directory) {
  m <- jsonlite::read_json(file.path(directory, 'manifest.json'))
  files <- unlist(m$files, use.names = TRUE)
  keys <- c('nodes.dmp','names.dmp','merged.dmp','delnodes.dmp')
  if (!all(keys %in% names(files))) stop('Incomplete taxonomy snapshot manifest.')
  digest::digest(files[keys], algo = 'sha256')
}

localignr_taxonomy_db_close <- function(index) {
  if (!is.null(index$con) && DBI::dbIsValid(index$con))
    DBI::dbDisconnect(index$con, shutdown = TRUE)
  invisible(NULL)
}

localignr_taxonomy_db_connect <- function(directory, path = localignr_taxonomy_db_path(directory)) {
  if (!file.exists(path)) stop('Persistent taxonomy missing. Run Rscript inst/scripts/prepare_taxonomy_duckdb.R once, or restore this taxonomy snapshot.')
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir = path, read_only = TRUE)
  ok <- FALSE
  on.exit(if (!ok) DBI::dbDisconnect(con, shutdown = TRUE))
  m <- DBI::dbGetQuery(con, 'SELECT schema_version, fingerprint FROM scaffold_metadata')
  if (nrow(m) != 1L || !identical(m$schema_version, localignr_taxonomy_db_schema) ||
      !identical(m$fingerprint, localignr_taxonomy_db_fingerprint(directory)))
    stop('Persistent taxonomy schema or snapshot mismatch; rebuild it explicitly.')
  ok <- TRUE
  list(con = con, directory = directory)
}

# Parse only the needed fields. NCBI uses literal tab-pipe-tab separators.
# Empty files (merged/deleted) are supported.
localignr_taxonomy_db_ingest <- function(con, path, table, fields, positions) {
  f <- file(path, 'rt'); on.exit(close(f))
  repeat {
    lines <- readLines(f, n = 100000L, warn = FALSE)
    if (!length(lines)) break
    p <- strsplit(sub('\t\\|$', '', lines), '\t|\t', fixed = TRUE)
    if (any(lengths(p) < max(positions))) stop('Malformed taxonomy file: ', path)
    x <- as.data.frame(setNames(lapply(positions, function(k) vapply(p, `[`, '', k)), fields), stringsAsFactors = FALSE)
    DBI::dbAppendTable(con, table, x)
  }
}

# TaxonSampling-style subtree totals: leaf-to-root queue, then root-to-leaf depth.
# Each species-ranked node counts once, independently of sequence availability.
localignr_taxonomy_scaffold_counts <- function(nodes) {
  n <- nrow(nodes); parent <- match(nodes$parent, nodes$id)
  root <- which(nodes$id == '1' & nodes$parent == '1')
  if (length(root) != 1L || anyNA(parent)) stop('Invalid NCBI root or missing parent.')
  parent[root] <- NA_integer_
  child <- tabulate(parent[!is.na(parent)], nbins = n)
  remaining <- child; tips <- as.integer(child == 0L)
  species <- as.integer(nodes$rank == 'species'); depth <- integer(n)
  queue <- integer(n); leaves <- which(child == 0L)
  tail <- length(leaves); queue[seq_len(tail)] <- leaves; head <- 1L
  while (head <= tail) {
    i <- queue[head]; head <- head + 1L; p <- parent[i]
    if (!is.na(p)) {
      tips[p] <- tips[p] + tips[i]; species[p] <- species[p] + species[i]
      remaining[p] <- remaining[p] - 1L
      if (remaining[p] == 0L) { tail <- tail + 1L; queue[tail] <- p }
    }
  }
  if (tail != n) stop('Taxonomy contains a cycle.')
  for (i in rev(queue)) if (!is.na(parent[i])) depth[i] <- depth[parent[i]] + 1L
  data.frame(id = nodes$id, species_count = species, tip_count = tips, depth = depth, child_count = child)
}

localignr_taxonomy_db_build <- function(directory) {
  dest <- localignr_taxonomy_db_path(directory)
  if (file.exists(dest)) {
    index <- localignr_taxonomy_db_connect(directory)
    localignr_taxonomy_db_close(index)
    return(invisible(dest))
  }
  lock <- paste0(dest, '.build-lock')
  if (!dir.create(lock, showWarnings = FALSE)) stop('Taxonomy build already running (or stale lock): ', lock)
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (file.exists(dest)) return(invisible(dest))
  stage <- tempfile('.taxonomy-', tmpdir = directory, fileext = '.duckdb')
  con <- DBI::dbConnect(duckdb::duckdb(), dbdir = stage)
  on.exit({ if (DBI::dbIsValid(con)) DBI::dbDisconnect(con, shutdown = TRUE); unlink(c(stage, paste0(stage, '.wal'), paste0(stage, '.tmp')), recursive = TRUE) }, add = TRUE)
  message('Building persistent taxonomy: ', dest)
  DBI::dbExecute(con, 'CREATE TABLE raw_nodes(id VARCHAR, parent VARCHAR, rank VARCHAR)')
  DBI::dbExecute(con, 'CREATE TABLE names(id VARCHAR, name VARCHAR, name_class VARCHAR)')
  DBI::dbExecute(con, 'CREATE TABLE merged(old VARCHAR, new VARCHAR)')
  DBI::dbExecute(con, 'CREATE TABLE deleted(id VARCHAR)')
  localignr_taxonomy_db_ingest(con, file.path(directory,'nodes.dmp'), 'raw_nodes', c('id','parent','rank'), 1:3)
  localignr_taxonomy_db_ingest(con, file.path(directory,'names.dmp'), 'names', c('id','name','name_class'), c(1L,2L,4L))
  localignr_taxonomy_db_ingest(con, file.path(directory,'merged.dmp'), 'merged', c('old','new'), 1:2)
  localignr_taxonomy_db_ingest(con, file.path(directory,'delnodes.dmp'), 'deleted', 'id', 1L)
  DBI::dbExecute(con, 'CREATE UNIQUE INDEX raw_id ON raw_nodes(id)')
  DBI::dbExecute(con, 'CREATE UNIQUE INDEX merged_old ON merged(old)')
  message('Computing reference subtree counts (once per snapshot)')
  counts <- localignr_taxonomy_scaffold_counts(DBI::dbGetQuery(con, 'SELECT * FROM raw_nodes'))
  DBI::dbWriteTable(con, 'counts', counts); rm(counts)
  DBI::dbExecute(con, "CREATE TABLE nodes AS SELECT r.id,r.parent,r.rank,s.name,c.species_count,c.tip_count,c.depth,c.child_count FROM raw_nodes r JOIN counts c USING(id) LEFT JOIN (SELECT id,min(name) AS name FROM names WHERE name_class='scientific name' GROUP BY id) s USING(id)")
  if (DBI::dbGetQuery(con, 'SELECT count(*) AS n FROM nodes WHERE name IS NULL')$n > 0) stop('Missing scientific names in NCBI dump.')
  DBI::dbExecute(con, 'DROP TABLE raw_nodes'); DBI::dbExecute(con, 'DROP TABLE counts')
  DBI::dbExecute(con, 'CREATE UNIQUE INDEX nodes_id ON nodes(id)')
  DBI::dbExecute(con, 'CREATE INDEX nodes_parent ON nodes(parent)')
  DBI::dbExecute(con, 'ALTER TABLE names ADD COLUMN normalized_name VARCHAR')
  DBI::dbExecute(con, 'UPDATE names SET normalized_name = lower(name)')
  DBI::dbExecute(con, 'CREATE INDEX names_id ON names(id)')
  DBI::dbWriteTable(con, 'scaffold_metadata', data.frame(schema_version = localignr_taxonomy_db_schema,
    fingerprint = localignr_taxonomy_db_fingerprint(directory), built_utc = format(Sys.time(), tz='UTC', usetz=TRUE)))
  DBI::dbDisconnect(con, shutdown = TRUE)
  index <- localignr_taxonomy_db_connect(directory, path = stage)
  localignr_taxonomy_db_close(index)
  if (!file.rename(stage, dest)) stop('Could not publish taxonomy database.')
  invisible(dest)
}

# IDs are quoted through DBI, never concatenated as unchecked SQL.
localignr_taxonomy_sql_ids <- function(con, ids) {
  ids <- unique(as.character(ids)); ids <- ids[!is.na(ids) & nzchar(ids)]
  if (!length(ids)) return('NULL')
  paste(DBI::dbQuoteString(con, ids), collapse = ',')
}

localignr_taxonomy_get_nodes <- function(ids, index) {
  ids <- as.character(ids)
  if (is.null(index$con)) return(index$nodes[match(ids,index$nodes$id),,drop=FALSE])
  con <- index$con
  n <- DBI::dbGetQuery(con, paste0('SELECT * FROM nodes WHERE id IN (',localignr_taxonomy_sql_ids(con,ids),')'))
  n[match(ids,n$id),,drop=FALSE]
}

localignr_taxonomy_db_resolve <- function(ids, index) {
  ids <- as.character(ids); u <- unique(ids); r <- u; con <- index$con
  for (i in seq_len(100L)) {
    m <- DBI::dbGetQuery(con, paste0('SELECT old,new FROM merged WHERE old IN (',localignr_taxonomy_sql_ids(con,r),')'))
    next_id <- m$new[match(r,m$old)]; ok <- !is.na(next_id)
    if (!any(ok)) break
    if (i == 100L) stop('Unresolved merged TaxID chain.')
    r[ok] <- next_id[ok]
  }
  r <- localignr_taxonomy_get_nodes(r,index)$id
  unname(r[match(ids,u)])
}

# Return just the union of requested ancestral paths, including actual node IDs.
localignr_taxonomy_db_subset <- function(ids, index) {
  con <- index$con
  resolved <- localignr_taxonomy_db_resolve(ids,index)
  q <- paste0('WITH RECURSIVE ancestors(id,parent,rank,name) AS (',
    'SELECT id,parent,rank,name FROM nodes WHERE id IN (',localignr_taxonomy_sql_ids(con,resolved),') UNION ',
    'SELECT n.id,n.parent,n.rank,n.name FROM nodes n JOIN ancestors a ON n.id=a.parent WHERE a.id<>a.parent) SELECT * FROM ancestors')
  n <- DBI::dbGetQuery(con,q); n$parent_index <- match(n$parent,n$id)
  list(nodes=n, merged=data.frame(old=character(),new=character()), resolved=resolved)
}

localignr_taxonomy_db_find <- function(query,index,limit=50L) {
  query <- trimws(query); con <- index$con
  if (!nzchar(query)) return(data.frame(id=character(),name=character(),rank=character()))
  if (grepl('^[0-9]+$',query)) {
    n <- localignr_taxonomy_get_nodes(localignr_taxonomy_db_resolve(query,index),index)
    return(n[!is.na(n$id),c('id','name','rank'),drop=FALSE])
  }
  q <- tolower(query)
  # Search synonyms too; always display canonical scientific names; deduplicate IDs.
  DBI::dbGetQuery(con, "WITH matches AS (SELECT id,min(CASE WHEN normalized_name=? THEN 0 WHEN starts_with(normalized_name,?) THEN 1 ELSE 2 END) AS priority FROM names WHERE contains(normalized_name,?) GROUP BY id) SELECT n.id,n.name,n.rank FROM matches m JOIN nodes n USING(id) ORDER BY m.priority,n.name,n.id LIMIT ?", params=list(q,q,q,as.integer(limit)))
}
