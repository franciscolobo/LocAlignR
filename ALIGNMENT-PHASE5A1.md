# Phase 5A.1 — Compact visualization toolbars

The three inspector views retain their existing selectors and renderers. Display
and Export are labeled toolbar buttons that reveal one contextual control
panel at a time. Panels are in the normal document flow, not modal dialogs or
floating overlays, so they remain accessible within the independently scrolling
inspector. Close a panel by pressing its button again, pressing Escape, opening
another panel or switching tabs.

All controls remain mounted while their panel is hidden. The existing input IDs,
settings preferences, rendering functions and download handlers are preserved.
The overview and architecture export controls are initialized independently of
result availability and no longer recreated when the underlying figure changes.
Export formats continue to depend on installed optional packages. A figure must
be available before it can actually be exported. Pairwise export remains HTML.

The Focus and Go to controls have been removed, along with their active server
observers and position-jump JavaScript handler. Graphical views and exports
use full native coordinate ranges. Coordinate-window and position-lookup
helpers and their existing tests remain available internally. The architecture
View selector now lives in Display, using its original input ID and saved default.
Expand workspace and Maximize inspector remain available.

## Validation

- Open and close each toolbar panel, including via Escape; only one should be open.
- Change display settings, close the panel, and verify the figure still reflects them.
- Change tabs and reopen panels; temporary values should remain intact.
- Confirm Focus and Go to are absent and all graphics show full coordinates.
- Switch ribbons / dot plot within Display and verify the selection persists.
- Export HTML, SVG, and optional PDF/PNG when available; verify PNG options show only for PNG.
- Check narrow and expanded workspace widths, Settings, and the main Taxonomy tab.
- Run `testthat::test_local(".", reporter="check")` in a fresh R session.

No new dependencies, settings keys, computational changes or installer changes.
