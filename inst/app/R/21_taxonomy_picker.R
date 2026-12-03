# Native server-side Selectize choices and filter preview. The composition
# sidecar is the source of truth for observed taxa and mapped sequence counts.
# No database is opened on source().
localignr_picker_format_count <- function(n) {
  format(n, big.mark = ",", scientific = FALSE, trim = TRUE)
}

localignr_picker_empty_choices <- function() {
  data.frame(value = character(), label = character(), scientific = character(),
             aliases = character(), stringsAsFactors = FALSE)
}

# Shiny's server-side search can search fields other than the displayed label.
# Keep counts and ranks out of those fields so typing a TaxID does not match a
# sequence count. Fetch aliases only for represented nodes (bounded chunks).
localignr_picker_choices <- function(nodes, index = NULL) {

  # Retain the root in the composition hierarchy,
  # but do not offer it as a native search filter.
  nodes <- nodes[nodes$taxid != "1", , drop = FALSE]

  if (!nrow(nodes)) return(localignr_picker_empty_choices())
  ids <- as.character(nodes$taxid)
  aliases <- rep("", length(ids))
  if (!is.null(index)) {
    con <- index$con
    chunks <- split(ids, ceiling(seq_along(ids) / 5000L))
    for (chunk in chunks) {
      rows <- DBI::dbGetQuery(con, paste0(
        "SELECT id, string_agg(DISTINCT name, ' ') AS aliases FROM names ",
        "WHERE name_class <> 'scientific name' AND id IN (",
        localignr_taxonomy_sql_ids(con, chunk), ") GROUP BY id"))
      aliases[match(rows$id, ids)] <- rows$aliases
    }
    aliases[is.na(aliases)] <- ""
  }
  out <- data.frame(value = ids,
    label = sprintf("%s (%s; TaxID %s; %s seqs)", nodes$name, nodes$rank,
      ids, localignr_picker_format_count(nodes$subtree_sequence_count)),
    scientific = as.character(nodes$name), aliases = aliases,
    stringsAsFactors = FALSE)
  # Native Shiny search is substring-based and limits returned rows. Put short
  # IDs first, so a current exact numeric ID precedes longer substring matches.
  out[order(nchar(out$value), out$value), , drop = FALSE]
}

localignr_picker_load <- function(row, index) {
  comp <- localignr_composition_connect(row$taxonomy_map_path, row$taxonomy_dir)
  on.exit(localignr_taxonomy_db_close(comp), add = TRUE)
  nodes <- localignr_composition_get(comp)
  list(nodes = nodes, metadata = comp$metadata,
       choices = localignr_picker_choices(nodes, index))
}

# Preserve the literal saved IDs, resolving merged IDs only against the selected
# snapshot. Unknown/absent IDs remain visible; never silently broaden a filter.
localignr_picker_resolve <- function(ids, nodes, index = NULL) {
  ids <- unique(as.character(ids))
  ids <- ids[!is.na(ids) & nzchar(ids)]
  canonical <- ids
  missing <- !ids %in% nodes$taxid
  if (any(missing) && !is.null(index)) {
    canonical[missing] <- localignr_taxonomy_db_resolve(ids[missing], index)
  }
  data.frame(id = ids, canonical = canonical,
    represented = !is.na(canonical) & canonical %in% nodes$taxid,
    stringsAsFactors = FALSE)
}

# Special rows are only added for already-selected/restored IDs. The normal
# search corpus contains represented nodes only. Keep original ID values in
# strategies, including merged IDs; native engine configuration resolves them.
localignr_picker_selected_choices <- function(choices, resolved) {
  extra <- resolved[!resolved$id %in% choices$value, , drop = FALSE]
  if (!nrow(extra)) return(choices)
  pos <- match(extra$canonical, choices$value)
  labels <- paste0("TaxID ", extra$id, " (not represented in selected database)")
  ok <- extra$represented & !is.na(pos)
  labels[ok] <- paste0(choices$label[pos[ok]], " [saved TaxID ", extra$id[ok], "]")
  labels[extra$id == "1"] <- "root (TaxID 1; unsupported search filter)"
  rbind(data.frame(value = extra$id, label = labels,
    scientific = ifelse(ok, choices$scientific[pos], ""),
    aliases = ifelse(ok, choices$aliases[pos], ""), stringsAsFactors = FALSE), choices)
}

# Remove selected descendants of other selected nodes before summing their
# subtree counts. This is a union of clades, not a sum of all selected counts.
# Do not traverse the complete reference taxonomy; the induced hierarchy has
# every ancestor needed for this calculation.
localignr_picker_filter_preview <- function(nodes, metadata, resolved, mode) {
  if (!mode %in% c("include", "exclude")) stop("Expected an active taxonomy filter.")
  if (!nrow(resolved)) stop("Select at least one taxon.")
  if (any(!resolved$represented)) stop("Selected TaxIDs not represented: ",
    paste(resolved$id[!resolved$represented], collapse = ", "),
    ". Remove them or select a compatible database.")
  ids <- unique(resolved$canonical)
  parent <- match(nodes$parent_taxid, nodes$taxid)
  root <- which(nodes$taxid == "1" & nodes$parent_taxid == "1")
  if (length(root) != 1L || anyNA(parent) || anyDuplicated(nodes$taxid))
    stop("Invalid observed taxonomy hierarchy.")
  parent[root] <- NA_integer_
  selected <- match(ids, nodes$taxid)
  if (anyNA(selected)) stop("Selected taxon is absent from the hierarchy.")
  keep <- vapply(selected, function(i) {
    p <- parent[i]; steps <- 0L
    while (!is.na(p)) {
      if (p %in% selected) return(FALSE)
      p <- parent[p]; steps <- steps + 1L
      if (steps > nrow(nodes)) stop("Cycle in observed taxonomy hierarchy.")
    }
    TRUE
  }, logical(1))
  union <- sum(nodes$subtree_sequence_count[selected[keep]])
  mapped <- metadata$mapped_sequences[[1L]]
  total <- metadata$total_sequences[[1L]]
  unresolved <- metadata$unresolved_sequences[[1L]]
  if (!is.finite(union) || union < 0 || union > mapped || mapped + unresolved != total)
    stop("Invalid taxonomy composition totals.")
  retained <- if (mode == "include") union else mapped - union
  list(retained_mapped = retained, union_mapped = union,
       mapped = mapped, total = total, unresolved = unresolved,
       effective_taxids = ids[keep], overlapping_taxa = sum(!keep))
}
