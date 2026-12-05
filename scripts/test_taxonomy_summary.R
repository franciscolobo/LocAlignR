#!/usr/bin/env Rscript
# Standalone smoke test; no testthat, live NCBI data or registry changes needed.
for (f in c('01_metadata.R', '19_taxonomy_duckdb.R', '16_taxonomy_annotation.R', '17_taxonomy_summary.R'))
  source(file.path('inst/app/R', f))
n <- data.frame(id = c('1','40674','9606','10090','8782','9031'),
                parent = c('1','1','40674','40674','1','8782'),
                rank = c('no rank','class','species','species','class','species'),
                name = c('root','Mammalia','Homo sapiens','Mus musculus','Aves','Gallus gallus'))
n$parent_index <- match(n$parent,n$id)
index <- list(nodes = n)
xml <- XML::xmlParse(paste0('<BlastOutput><BlastOutput_iterations>',
  '<Iteration><Iteration_hits><Hit><Hsp/><Hsp/></Hit><Hit><Hsp/></Hit></Iteration_hits></Iteration>',
  '<Iteration><Iteration_hits><Hit><Hsp/></Hit><Hit><Hsp/></Hit></Iteration_hits></Iteration>',
  '</BlastOutput_iterations></BlastOutput>'), asText = TRUE)
df <- data.frame(query_ID = rep('same',5), hit_ID = c('human','human','mouse','bird','unknown'))
meta <- data.frame(id = c('human','mouse','bird'), taxon_id = c('9606','10090','9031'))
rows <- localignr_taxonomy_summary_rows(df, meta, xml)
paths <- localignr_taxonomy_paths(rows$taxon_id, index)
summary_for <- function(unit) localignr_taxonomy_rank_summary(rows, 'class', paths, index, unit)
h <- summary_for('hsps'); s <- summary_for('subjects'); t <- summary_for('taxa')
stopifnot(identical(rows$xml_row, 1:5), identical(rows$query_iteration, c(1L,1L,1L,2L,2L)),
          sum(h$count) == 5L, sum(s$count) == 4L, sum(t$count) == 3L,
          h$count[match('40674',h$group)] == 3L, s$count[match('40674',s$group)] == 2L,
          h$count[match('',h$group)] == 1L, !'' %in% t$group)
root <- localignr_taxonomy_children_summary(rows, paths, '1', index, 'subjects')
stopifnot(identical(root$count[match(c('40674','8782','unresolved'), root$node)], c(2L,1L,1L)))
children <- localignr_taxonomy_children_summary(rows, paths, '40674', index, 'hsps')
stopifnot(identical(children$count[match(c('9606','10090'),children$node)], c(2L,1L)))
keys <- localignr_taxonomy_group(rows, 'class', paths, index)
stopifnot(identical(rows$xml_row[keys == '8782'], 4L),
          nrow(summary_for('taxa')) == 2L)
cat('PASS: taxonomy rank counts, hierarchy, distinct query iterations and original XML row offsets.\n')
