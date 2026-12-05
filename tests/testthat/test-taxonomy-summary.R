summary_fixture <- function() {
  n <- data.frame(id = c('1','2','3','4','5','6','7'), parent = c('1','1','2','2','1','5','1'),
                  rank = c('no rank','class','species','species','class','species','no rank'),
                  name = c('root','Same class','Species A','Species B','Same class','Species C','Unranked'),
                  stringsAsFactors = FALSE)
  n$parent_index <- match(n$parent, n$id)
  index <- list(nodes = n)
  rows <- data.frame(hit_ID = c('a','a','b','c','d','e','f'),
                     taxon_id = c('3','3','3','4','6',NA,'7'), stringsAsFactors = FALSE)
  list(index = index, rows = rows, paths = localignr_taxonomy_paths(rows$taxon_id, index))
}

test_that('rank summaries distinguish node IDs and count the requested units', {
  f <- summary_fixture()
  summarize <- function(unit) localignr_taxonomy_rank_summary(f$rows, 'class', f$paths, f$index, unit)
  h <- summarize('hsps'); s <- summarize('subjects'); t <- summarize('taxa')
  get_count <- function(x, id) x$count[match(id, x$group)]
  expect_equal(get_count(h, '2'), 4L)
  expect_equal(get_count(s, '2'), 3L)
  expect_equal(get_count(t, '2'), 2L)
  expect_equal(get_count(h, '5'), 1L)
  expect_equal(get_count(h, ''), 2L)
  expect_equal(get_count(t, ''), 1L)
  expect_equal(sum(h$count), 7L)
  expect_equal(sum(s$count), 6L)
  expect_equal(sum(t$count), 4L)
  expect_equal(sum(t$percent), 100)
  expect_equal(h$label[h$group == '2'], h$label[h$group == '5'])
  expect_equal(localignr_taxonomy_group(f$rows, 'class', f$paths, f$index), c('2','2','2','2','5','',''))
  expect_equal(nrow(localignr_taxonomy_rank_summary(f$rows[FALSE, ], 'class', f$paths, f$index)), 0L)
})

test_that('hierarchy counts follow actual parent links and retain unresolved hits at root', {
  f <- summary_fixture()
  expect_equal(f$paths[['3']], c('1','2','3'))
  h <- localignr_taxonomy_children_summary(f$rows, f$paths, '1', f$index, 'subjects')
  expect_equal(h$count[match(c('2','5','7','unresolved'), h$node)], c(3L,1L,1L,1L))
  h <- localignr_taxonomy_children_summary(f$rows, f$paths, '2', f$index, 'subjects')
  expect_equal(h$count[match(c('3','4'), h$node)], c(2L,1L))
  h <- localignr_taxonomy_children_summary(f$rows, f$paths, '3', f$index, 'subjects')
  expect_equal(h$node, 'direct'); expect_equal(h$count, 2L)
  expect_equal(nrow(localignr_taxonomy_children_summary(f$rows[FALSE, ], f$paths, '2', f$index)), 0L)
})

test_that('subset rows preserve XML offsets and separate repeated query descriptions', {
  xml <- XML::xmlParse(paste0('<BlastOutput><BlastOutput_iterations>',
    '<Iteration><Iteration_query-def>same</Iteration_query-def><Iteration_hits><Hit><Hsp/><Hsp/></Hit></Iteration_hits></Iteration>',
    '<Iteration><Iteration_query-def>no hit</Iteration_query-def><Iteration_hits/></Iteration>',
    '<Iteration><Iteration_query-def>same</Iteration_query-def><Iteration_hits><Hit><Hsp/></Hit></Iteration_hits></Iteration>',
    '</BlastOutput_iterations></BlastOutput>'), asText = TRUE)
  df <- data.frame(query_ID = rep('same',3), hit_ID = c('a','a','b'))
  meta <- data.frame(id = c('a','b'), taxon_id = c('3','6'))
  rows <- localignr_taxonomy_summary_rows(df, meta, xml)
  expect_equal(rows$xml_row, 1:3)
  expect_equal(rows$query_iteration, c(1L,1L,3L))
  expect_equal(rows$xml_row[rows$taxon_id == '6'], 3L)
  expect_error(localignr_taxonomy_summary_rows(df[1,], meta, xml), 'iteration counts')
})
