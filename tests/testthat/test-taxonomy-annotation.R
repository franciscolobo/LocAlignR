test_that("lineage lookup resolves merged IDs and leaves unknown IDs unassigned", {
  dir <- tempfile(); dir.create(dir); on.exit(unlink(dir, recursive = TRUE))
  writeLines(c("1\t|\t1\t|\tno rank\t|\t", "40674\t|\t1\t|\tclass\t|\t",
               "9606\t|\t40674\t|\tspecies\t|\t"), file.path(dir, "nodes.dmp"))
  writeLines(c("1\t|\troot\t|\t\t|\tscientific name\t|",
               "40674\t|\tMammalia\t|\t\t|\tscientific name\t|",
               "9606\t|\tHomo sapiens\t|\t\t|\tscientific name\t|",
               "9606\t|\thuman\t|\t\t|\tcommon name\t|"), file.path(dir, "names.dmp"))
  writeLines("999\t|\t9606\t|", file.path(dir, "merged.dmp"))
  writeLines("42\t|", file.path(dir, "delnodes.dmp"))
  hashes <- setNames(vapply(file.path(dir, c("nodes.dmp", "names.dmp", "merged.dmp", "delnodes.dmp")), localignr_taxonomy_sha256, "", USE.NAMES = FALSE), c("nodes.dmp", "names.dmp", "merged.dmp", "delnodes.dmp"))
  jsonlite::write_json(list(files = as.list(hashes)), file.path(dir, "manifest.json"), auto_unbox = TRUE)
  localignr_taxonomy_db_build(dir)
  idx <- localignr_taxonomy_index(dir)
  on.exit(localignr_taxonomy_db_close(idx), add = TRUE, after = FALSE)
  out <- localignr_taxonomy_lineages(c("9606", "999", "42", NA, "9606"), idx)
  expect_equal(out$taxon_id, c("9606", "9606", NA, NA, "9606"))
  expect_equal(out$taxon_class[1], "Mammalia")
  expect_equal(out$taxon_species[1], "Homo sapiens")
  expect_equal(out$taxon_lineage[1], "root; Mammalia; Homo sapiens")
  expect_equal(localignr_taxonomy_find("homo", idx)$id, "9606")
  expect_equal(localignr_taxonomy_find("human", idx)$id, "9606")
  expect_equal(localignr_taxonomy_get_nodes("1", idx)$species_count, 1L)
  expect_equal(localignr_taxonomy_get_nodes("9606", idx)$depth, 2L)
  expect_equal(localignr_taxonomy_paths("9606", idx)[[1]], c("1", "40674", "9606"))
  expect_match(localignr_taxonomy_picker_labels("42", idx)[[1]]$label, "unresolved")
  expect_equal(localignr_taxonomy_find("999", idx)$id, "9606")
  mapping <- data.frame(id = "sp|P12345|TEST_HUMAN", taxid = "9606")
  ann <- localignr_taxonomy_annotate(c("P12345", "unmapped", "P12345"), empty_subject_meta(), mapping, idx)
  expect_equal(ann$id, c("P12345", "unmapped"))
  expect_equal(ann$taxon_id, c("9606", NA))
})

test_that("subject metadata joins preserve row count, order and exact identifiers", {
  meta <- data.frame(id = c("a|shared", "b|shared", "sp|P12345|TEST_HUMAN"), taxid = c("1", "2", "9606"))
  hits <- data.frame(hit_ID = c("b|shared", "shared", "P12345", "b|shared"))
  out <- localignr_join_subject_meta(hits, meta)
  expect_equal(out$hit_ID, hits$hit_ID)
  expect_equal(out$taxid, c("2", NA, "9606", "2"))
  expect_equal(localignr_join_subject_meta(hits, empty_subject_meta()), hits)
})

test_that("taxonomy picker stores IDs, supports merged IDs and retains unresolved selections", {
  idx <- list(nodes = data.frame(id = c("1", "9606", "10090"), parent = c("1", "1", "1"),
    parent_index = c(1L, 1L, 1L), rank = c("no rank", "species", "species"),
    name = c("root", "Homo sapiens", "Mus musculus")),
    merged = data.frame(old = "999", new = "9606"))
  found <- localignr_taxonomy_find("homo", idx)
  expect_equal(localignr_taxonomy_picker_options(found)[[1]]$value, "9606")
  merged <- localignr_taxonomy_picker_options(localignr_taxonomy_find("999", idx), "999")
  expect_equal(merged[[1]]$value, "9606")
  expect_match(merged[[1]]$label, "formerly 999")
  restored <- localignr_taxonomy_picker_labels(c("9606", "999", "42"), idx)
  expect_equal(vapply(restored, `[[`, "", "value"), c("9606", "999", "42"))
  expect_match(restored[[2]]$label, "merged into 9606")
  expect_match(restored[[3]]$label, "unresolved")
  expect_equal(localignr_taxonomy_filter("include", c("9606", "10090"))$ids, c("9606", "10090"))
})
