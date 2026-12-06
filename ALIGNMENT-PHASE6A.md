# Phase 6A — Initial release audit

Baseline: reconstructed Phase 5D development source, not a fresh checkout of the user's branch. Apply only the included files/patch. No version change or packaging changes.

## Corrections

- The existing shell consistency audit had three MISS entries: server preference saving now delegates to `localignr_update_preferences`; the test helper omitted the curated taxonomy and treemap modules. Updated the audit to follow the preference wrapper and loaded the missing modules in the test helper. Curated installation remains installer-only.
- Removed `library(plyr)` from the server; the only plyr use is explicitly qualified `plyr::rbind.fill`. Keep the package dependency. This removes one source of search-path conflicts, not proof that all prior test warnings are resolved.
- Missing taxonomy manifests return FALSE without attempting a file read. Other malformed manifests continue to fail closed.
- Internal process logs are removed after use; an explicitly supplied stdout file remains caller-owned. Successfully parsed BLAST/DIAMOND XML files are removed after parsing; failed XML remains in the session temp directory for debugging. The in-memory XML is retained for existing exports.
- Added regression tests for missing manifests, treemap area conservation, and namespace-qualified Shiny validation calls. Existing test configuration safety guards are unchanged.

## Checks performed

- Existing shell consistency audit: no MISS or WARN entries after fixes.
- JavaScript syntax: Node syntax checks on application JS files passed.
- Git diff whitespace check passed.
- R runtime unavailable: no R tests or package checks executed here.

## Remaining release gates

- Run full suite in a fresh R session, inspect all remaining warnings, and run R CMD check (including suggested export dependencies). Compare with a fresh repository checkout before release.
- Exercise search/upload errors, notifications, cached results, preference persistence and all exports in a real browser. Server flush does not guarantee browser paint during synchronous work.
- Audit untrusted XML/HTML and filesystem inputs more deeply, including local external entities, malformed input, escaping, resource limits and large reports. The existing parser uses NONET and disables entity replacement, which is not a complete security audit.
- Real aligner fixtures for all seven programs, including reverse/translated coordinates and multi-batch XML; verify original query order.
- Benchmark memory and time for large searches; evaluate in-memory XML cache growth and retained failed XML/log diagnostics. Verify export fidelity and PDF/PNG runtime dependencies.
- Validate package recipes, upgrades and clean installs on supported platforms in Phase 6E.

No claim of release readiness until these checks are complete.
