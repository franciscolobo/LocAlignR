# Phase 5D — operation progress

Temporary native Shiny notifications replace the old modal process bar and parsing spinner. Search and XML upload own a notification through the first reactive flush; later lazy rendering gets a separate notification. External process polling reports elapsed seconds rather than estimated percentages. XML batch normalization and enhanced HTML report loops report actual completed units, using report scope and illustration limits. The report writer retains the Phase 5C styling correction.

Database construction (including resource downloads and indexing), taxonomy composition/treemap preparation, Excel/CSV/TSV, job/legacy HTML reports and graphic export have stage notifications. Taxonomy downloads and native conversions remain indeterminate; no network transfer percentage is inferred. Small table redraws outside a search skip the notification. Fast operations may complete before a notification is visibly painted.

All work remains synchronous in R. A native notification is not a cancellation control or a guarantee of browser responsiveness. Check browser delivery during the long BLAST search and a complete HTML report, including the report modal, and verify that progress disappears when the work returns or fails. First flush completion is server-side, not a browser paint acknowledgement. No dependencies or installer changes.

## Validation

Run `testthat::test_local('.', reporter='check')` in a fresh R session. Tests exercise notification ID reuse/cleanup, callback forwarding, batch counts and scoped report counts. Manually test a multibatch BLAST search, DIAMOND, XML upload, report download, taxonomy visualization, database construction and a deliberately failed search. Verify that previous valid results remain available on a failed search and the temporary notification disappears.
