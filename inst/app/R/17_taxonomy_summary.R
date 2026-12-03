# Exploratory summaries of returned HSPs, not of the searched database.
# Taxonomy is joined without changing the XML row order.
localignr_taxonomy_summary_rows <- function(df, meta, xml_doc = NULL) {
  out <- localignr_join_subject_meta(df, meta)
  out$xml_row <- seq_len(nrow(out))
  if (!is.null(xml_doc)) {
    # Follow the same traversal as parse_blast_xml_to_df(). Repeated query
    # descriptions must not collapse distinct FASTA queries.
    iterations <- XML::getNodeSet(xml_doc, '//Iteration')
    counts <- vapply(iterations, function(iter) {
      hits <- XML::getNodeSet(iter, 'Iteration_hits//Hit')
      sum(vapply(hits, function(hit) length(XML::getNodeSet(hit, './/Hsp')), integer(1)))
    }, numeric(1))
    if (sum(counts) != nrow(out)) stop('XML iteration counts differ from parsed HSP rows.')
    out$query_iteration <- rep(seq_along(iterations), counts)
  }
  out
}

localignr_taxonomy_units <- function(rows, unit = 'subjects') {
  unit <- match.arg(unit, c('subjects', 'hsps', 'taxa'))
  if (unit == 'hsps') return(rows)
  key <- if (unit == 'subjects') as.character(rows$hit_ID) else as.character(rows$taxon_id)
  # Unknown taxa cannot be counted as distinct identified taxa.
  keep <- !is.na(key) & nzchar(key) & !duplicated(key)
  rows[keep, , drop = FALSE]
}

# Group by rank-specific node ID, not name (names need not be unique).
localignr_taxonomy_group <- function(rows, rank, paths, index) {
  if (!rank %in% c('name', localignr_taxonomy_ranks)) stop('Invalid taxonomy rank.')
  ids <- as.character(rows$taxon_id)
  unique_ids <- unique(ids)
  node_ids <- unique(unlist(paths, use.names = FALSE))
  node_ranks <- stats::setNames(localignr_taxonomy_get_nodes(node_ids, index)$rank, node_ids)
  keys <- vapply(unique_ids, function(id) {
    if (is.na(id) || !nzchar(id)) return('')
    path <- paths[[id]]
    if (!length(path)) return('')
    if (rank == 'name') return(id)
    # Paths run root to leaf: choose the closest ancestor of the requested rank.
    ranks <- node_ranks[path]
    hits <- which(ranks == rank)
    if (length(hits)) path[tail(hits, 1L)] else ''
  }, character(1))
  unname(keys[match(ids, unique_ids)])
}

localignr_taxonomy_group_labels <- function(keys, index) {
  labels <- localignr_taxonomy_get_nodes(keys, index)$name
  labels[!is.na(keys) & keys != '' & is.na(labels)] <- '(No scientific name)'
  labels[keys == ''] <- '(Unassigned at this rank)'
  labels
}

localignr_taxonomy_rank_summary <- function(rows, rank, paths, index, unit = 'subjects') {
  rows <- localignr_taxonomy_units(rows, unit)
  keys <- localignr_taxonomy_group(rows, rank, paths, index)
  counts <- table(keys)
  out <- data.frame(group = as.character(names(counts)), count = as.integer(counts), stringsAsFactors = FALSE)
  out$label <- localignr_taxonomy_group_labels(out$group, index)
  out$percent <- if (nrow(out)) 100 * out$count / sum(out$count) else numeric()
  out[order(-out$count, out$label), , drop = FALSE]
}

# Actual NCBI node IDs, not strings split from display lineages.
localignr_taxonomy_paths <- function(ids, index) {
  if (!is.null(index$con)) index <- localignr_taxonomy_db_subset(ids, index)
  n <- index$nodes
  ids <- unique(as.character(ids))
  ids <- ids[!is.na(ids) & nzchar(ids)]
  starts <- match(ids, n$id)
  paths <- lapply(starts, function(j) {
    path <- integer()
    while (!is.na(j) && !j %in% path) {
      path <- c(path, j)
      j <- n$parent_index[j]
    }
    rev(n$id[path])
  })
  stats::setNames(paths, ids)
}

localignr_taxonomy_children_summary <- function(rows, paths, node, index, unit = 'subjects') {
  rows <- localignr_taxonomy_units(rows, unit)
  ids <- as.character(rows$taxon_id)
  # Compute categories once per distinct taxon rather than once per HSP.
  unique_ids <- unique(ids)
  groups <- vapply(unique_ids, function(id) {
    path <- if (!is.na(id) && nzchar(id)) paths[[id]] else NULL
    if (!length(path)) return(if (node == '1') 'unresolved' else NA_character_)
    pos <- match(node, path)
    if (is.na(pos)) return(NA_character_)
    if (pos == length(path)) return('direct')
    path[pos + 1L]
  }, character(1))
  keys <- groups[match(ids, unique_ids)]
  counts <- table(keys)
  out <- data.frame(node = as.character(names(counts)), count = as.integer(counts), stringsAsFactors = FALSE)
  nodes <- localignr_taxonomy_get_nodes(out$node, index)
  out$name <- nodes$name
  out$rank <- nodes$rank
  out$name[out$node == 'direct'] <- '(Assigned directly to this node)'
  out$name[out$node == 'unresolved'] <- '(Unresolved taxonomy)'
  out[order(-out$count, out$name), , drop = FALSE]
}
