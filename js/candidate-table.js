// Filters and cell rendering for the candidate-paper table.
//
// Filters read the raw rows from the "curator-table-data" JSON block, not the
// rendered cells, so a cell like "gut; mouth" matches either single value.
(function(root) {
  const VALUE_SEP = "; ";

  function splitValues(cell) {
    return String(cell == null ? "" : cell).split(VALUE_SEP)
      .map(v => v.trim()).filter(Boolean);
  }

  // filters: { values: { column: chosen value }, yearFrom, yearTo }
  function rowMatches(row, filters, blankValue) {
    const values = filters.values || {};
    for (const col of Object.keys(values)) {
      const chosen = values[col];
      if (!chosen) continue;
      const cell = splitValues(row[col]);
      if (chosen === blankValue ? cell.length > 0 : cell.indexOf(chosen) === -1) return false;
    }
    if (filters.yearFrom || filters.yearTo) {
      const year = Number(row.Year);
      if (!year) return false; // unknown year can't satisfy a year range
      if (filters.yearFrom && year < filters.yearFrom) return false;
      if (filters.yearTo && year > filters.yearTo) return false;
    }
    return true;
  }

  function renderPmid(data, type) {
    if (type !== "display") return data;
    const pmid = String(data).replace(/\D/g, "");
    return '<a href="https://pubmed.ncbi.nlm.nih.gov/' + pmid + '/" target="_blank" rel="noopener"' +
      ' aria-label="PMID ' + pmid + ' on PubMed (opens in a new tab)">' + pmid + "</a>" +
      '<button type="button" class="cd-row-feedback" data-pmid="' + pmid + '"' +
      ' aria-label="Give feedback on PMID ' + pmid + '">Feedback</button>';
  }

  // Blank means unknown, never "no".
  function renderYesNo(data, type) {
    const label = data === "yes" ? "Yes" : data === "no" ? "No" : "Unknown";
    if (type !== "display") return label;
    return '<span class="cd-flag cd-flag-' + label.toLowerCase() + '">' + label + "</span>";
  }

  // On phones each row becomes a card and these labels replace the header row.
  function labelCell(labels) {
    return function(td, cellData, rowData, rowIndex, colIndex) {
      td.setAttribute("data-label", labels[colIndex] || "");
    };
  }

  function readFilters(doc) {
    const values = {};
    doc.querySelectorAll("select[data-filter-column]").forEach(el => {
      values[el.getAttribute("data-filter-column")] = el.value;
    });
    const year = id => {
      const el = doc.getElementById(id);
      return el ? parseInt(el.value, 10) || null : null;
    };
    return { values: values, yearFrom: year("filter-year-from"), yearTo: year("filter-year-to") };
  }

  // Called from the table's initComplete with its DataTables API object.
  function init(api) {
    const doc = root.document;
    const rows = JSON.parse(doc.getElementById("curator-table-data").textContent);
    const blankValue = JSON.parse(doc.getElementById("curator-config").textContent).blank_filter_value;
    const tableNode = api.table().node();
    const countEl = doc.getElementById("filter-count");
    // A copy: DataTables edits its own order arrays when a header is clicked.
    const rankOrder = JSON.stringify(api.order());
    let filters = readFilters(doc);

    // Let keyboard users focus the wide table and scroll it with arrow keys.
    const scroller = tableNode.closest(".cd-table-scroll");
    if (scroller) {
      scroller.tabIndex = 0;
      scroller.setAttribute("role", "region");
      scroller.setAttribute("aria-label", "Candidate papers table");
    }

    root.jQuery.fn.dataTable.ext.search.push(function(settings, searchData, dataIndex) {
      return settings.nTable !== tableNode || rowMatches(rows[dataIndex], filters, blankValue);
    });

    function showCount() {
      if (countEl) {
        countEl.textContent = "Showing " + api.rows({ search: "applied" }).count() +
          " of " + rows.length + " papers";
      }
    }
    function apply() {
      filters = readFilters(doc);
      api.draw();
    }

    api.on("draw", showCount);
    doc.querySelectorAll("#paper-filters select, #paper-filters input").forEach(el => {
      el.addEventListener(el.tagName === "SELECT" ? "change" : "input", apply);
    });
    const form = doc.getElementById("paper-filters");
    if (form) {
      form.addEventListener("submit", evt => evt.preventDefault());
      // "reset" fires before the controls are cleared, so clear them first.
      form.addEventListener("reset", function(evt) {
        evt.preventDefault();
        form.querySelectorAll("select, input").forEach(el => { el.value = ""; });
        filters = readFilters(doc);
        api.search("").order(JSON.parse(rankOrder)).draw();
      });
    }
    // The browser may have restored filter choices on a page reload.
    apply();
  }

  const CandidateTable = { splitValues, rowMatches, renderPmid, renderYesNo, labelCell, init };
  root.CandidateTable = CandidateTable;
  if (typeof module !== "undefined" && module.exports) module.exports = CandidateTable;
})(typeof window !== "undefined" ? window : globalThis);
