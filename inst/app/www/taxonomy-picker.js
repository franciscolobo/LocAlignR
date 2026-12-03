/* Bounded asynchronous taxonomy search. Selectize's existing Shiny binding
 * owns the selected TaxIDs; only candidate options travel through this bridge. */
window.localignrTaxonomyPicker = function (picker) {
  var token = 0;
  var timer;
  function selected(id) { return picker.items.indexOf(String(id)) !== -1; }
  function prune() {
    Object.keys(picker.options).forEach(function (id) {
      if (!selected(id)) picker.removeOption(id, true);
    });
    picker.clearCache();
  }
  function put(option) {
    var id = String(option.value);
    var data = {};
    data[picker.settings.valueField] = id;
    data[picker.settings.labelField] = option.label;
    if (Object.prototype.hasOwnProperty.call(picker.options, id)) picker.updateOption(id, data);
    else picker.addOption(data);
  }
  function query(text) {
    clearTimeout(timer);
    var current = ++token;
    // Keep the selected chips and discard results from previous searches.
    prune();
    picker.refreshOptions(false);
    timer = setTimeout(function () {
      Shiny.setInputValue('taxonomy_picker_query', {query: text, token: current}, {priority: 'event'});
    }, 350);
  }
  picker.on('type', query);
  Shiny.addCustomMessageHandler('localignr-taxonomy-results', function (message) {
    if (message.token !== token) return;
    prune();
    (message.choices || []).forEach(put);
    picker.refreshOptions(picker.isFocused && !!picker.$control_input.val());
  });
  Shiny.addCustomMessageHandler('localignr-taxonomy-reset', function (message) {
    ++token;
    clearTimeout(timer);
    prune();
    // Labels from a different snapshot must not be represented as current.
    picker.items.slice().forEach(function (id) { put({value: id, label: 'TaxID ' + id}); });
    if (picker.isFocused && picker.$control_input.val()) query(picker.$control_input.val());
  });
  Shiny.addCustomMessageHandler('localignr-taxonomy-restore', function (message) {
    ++token;
    clearTimeout(timer);
    picker.clear(true);
    prune();
    var ids = (message.ids || []).map(String);
    ids.forEach(function (id) { put({value: id, label: 'TaxID ' + id}); });
    picker.setValue(ids);
    // clear(true) can otherwise suppress the notification for an empty restore.
    if (!ids.length) picker.trigger('change', picker.getValue());
  });
  Shiny.addCustomMessageHandler('localignr-taxonomy-labels', function (message) {
    (message.choices || []).forEach(function (option) {
      if (selected(option.value)) put(option);
    });
  });
};
