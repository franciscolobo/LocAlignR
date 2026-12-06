/* Local, dependency-free navigation and splitter controls for the results workspace. */
(function () {
  'use strict';
  function byId(id) { return document.getElementById(id); }
  function refreshTable() {
    window.dispatchEvent(new Event('resize'));
    if (window.jQuery && jQuery.fn.dataTable) {
      jQuery('#alignmentResults table:visible').each(function () {
        if (jQuery.fn.dataTable.isDataTable(this)) jQuery(this).DataTable().columns.adjust();
      });
    }
  }
  function send(name, el) {
    var row = Number(el.getAttribute('data-xml-row'));
    if (Number.isSafeInteger(row) && row > 0 && window.Shiny) Shiny.setInputValue(name, row, {priority:'event'});
  }
  function toggleSidebar() {
    var sidebar = byId('lar-global-sidebar'), b = byId('lar-focus-results');
    if (!sidebar || !b) return;
    var col = sidebar.closest('.col-sm-4');
    if (!col || !col.parentElement) return;
    var hidden = col.parentElement.classList.toggle('lar-focus-row');
    var label = hidden ? 'Restore sidebar' : 'Hide sidebar';
    b.setAttribute('aria-expanded', String(!hidden));
    b.setAttribute('aria-label', label);
    b.setAttribute('title', label);
    refreshTable();
  }
  document.addEventListener('click', function (e) {
    var target = e.target.closest && e.target.closest('.lar-inspect-row,.lar-hsp-segment,.lar-architecture-hsp,#lar-focus-results,#lar-max-inspector,#lar-max-taxonomy');
    if (!target) return;
    if (target.classList.contains('lar-inspect-row') || target.classList.contains('lar-hsp-segment') || target.classList.contains('lar-architecture-hsp')) {
      e.preventDefault(); e.stopPropagation();
      send(target.classList.contains('lar-inspect-row') ? 'workspace_inspect' : target.classList.contains('lar-architecture-hsp') ? 'workspace_architecture_hsp' : 'workspace_overview_hsp', target);
    } else if (target.id === 'lar-focus-results') {
      toggleSidebar();
    } else if (target.id === 'lar-max-taxonomy') {
      var tax = byId('lar-taxonomy-workspace');
      if (!tax) return;
      var expanded = tax.classList.toggle('lar-tax-maximized');
      target.setAttribute('aria-pressed', String(expanded));
      target.textContent = expanded ? 'Restore visualization' : 'Maximize visualization';
      refreshTable();
    } else {
      var split = byId('lar-results-split');
      if (!split) return;
      var on = split.classList.toggle('lar-maximized');
      target.setAttribute('aria-pressed', String(on));
      target.textContent = on ? 'Restore split' : 'Maximize inspector';
      refreshTable();
    }
  }, true);
  function setSplit(pct) {
    var split = byId('lar-results-split'), divider = byId('lar-results-divider');
    if (!split || !divider) return;
    var height = split.clientHeight;
    if (!height) return;
    var lower = 115 / height * 100, upper = 100 - 145 / height * 100;
    pct = Math.max(lower, Math.min(upper, pct));
    split.style.setProperty('--lar-top', pct + '%');
    divider.setAttribute('aria-valuenow', String(Math.round(pct)));
  }
  function installPreferencesHandler() {
    if (!window.Shiny) return;
    Shiny.addCustomMessageHandler("lar-display-split", function(pct) {
      var split = byId("lar-results-split"), divider = byId("lar-results-divider");
      if (!split || !divider || !Number.isFinite(Number(pct))) return;
      pct = Math.max(25, Math.min(65, Number(pct)));
      split.style.setProperty("--lar-top", pct + "%");
      divider.setAttribute("aria-valuenow", String(pct));
      refreshTable();
    });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", installPreferencesHandler);
  else installPreferencesHandler();
  var dragging = null;
  document.addEventListener('pointerdown', function(e) {
    var divider = e.target.closest && e.target.closest('#lar-results-divider');
    if (!divider || e.button !== 0) return;
    dragging = e.pointerId; divider.setPointerCapture(e.pointerId); e.preventDefault();
  });
  document.addEventListener('pointermove', function(e) {
    if (dragging !== e.pointerId) return;
    var split = byId('lar-results-split');
    if (!split) return;
    var rect = split.getBoundingClientRect();
    if (rect.height) setSplit(100*(e.clientY-rect.top)/rect.height);
  });
  function finish(e) { if (dragging === e.pointerId) { dragging = null; refreshTable(); } }
  document.addEventListener('pointerup', finish);
  document.addEventListener('pointercancel', finish);
  document.addEventListener('lostpointercapture', finish);
  document.addEventListener('keydown', function(e) {
    var el = e.target;
    if (el.classList && (el.classList.contains('lar-hsp-segment') || el.classList.contains('lar-architecture-hsp')) && (e.key === 'Enter' || e.key === ' ')) {
      e.preventDefault(); send(el.classList.contains('lar-architecture-hsp') ? 'workspace_architecture_hsp' : 'workspace_overview_hsp', el);
    } else if (el.id === 'lar-results-divider' && ['ArrowUp','ArrowDown','Home','End'].includes(e.key)) {
      e.preventDefault(); var pct = Number(el.getAttribute('aria-valuenow'));
      setSplit(e.key==='Home'?0:e.key==='End'?100:pct+(e.key==='ArrowUp'?-5:5)); refreshTable();
    }
  });
  // Keep global sidebar state when changing tabs.
  function installTabListener() {
    if (window.jQuery) jQuery(document).on('shown.bs.tab', refreshTable);
  }
  if (document.readyState==='loading') document.addEventListener('DOMContentLoaded',installTabListener);
  else installTabListener();
}());

/* Keep contextual controls mounted; reveal only one panel at a time. */
(function () {
  'use strict';
  function setMenu(button, open) {
    var panel = document.getElementById(button.getAttribute('data-lar-menu'));
    if (!panel) return;
    panel.hidden = !open;
    button.setAttribute('aria-expanded', String(open));
  }
  function closeMenus(except) {
    document.querySelectorAll('.lar-menu-button[aria-expanded="true"]').forEach(function (button) {
      if (button !== except) setMenu(button, false);
    });
  }
  document.addEventListener('click', function (event) {
    var button = event.target.closest && event.target.closest('.lar-menu-button');
    if (button) {
      var open = button.getAttribute('aria-expanded') !== 'true';
      closeMenus(button);
      setMenu(button, open);
      if (open) window.dispatchEvent(new Event('resize'));
      return;
    }
  });
  document.addEventListener('keydown', function (event) {
    if (event.key !== 'Escape' || event.defaultPrevented) return;
    var panel = event.target.closest && event.target.closest('.lar-menu-panel');
    var button = event.target.closest && event.target.closest('.lar-menu-button[aria-expanded="true"]');
    if (panel) button = Array.from(document.querySelectorAll('.lar-menu-button')).find(function (b) {
      return b.getAttribute('data-lar-menu') === panel.id;
    });
    if (button) { setMenu(button, false); button.focus(); }
  });
  function bindTabs() {
    if (window.jQuery) jQuery(document).on('shown.bs.tab', function () { closeMenus(); });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', bindTabs);
  else bindTabs();
}());
