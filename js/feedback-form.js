// Paper feedback form: a verdict and a comment on one paper, saved as a
// one-row CSV that is either put in a new GitHub issue or downloaded.
(function(root) {
  const NOT_REVIEWED = "Not reviewed";
  const VERDICTS = ["Curatable", "Not curatable", "Uncertain"];
  // Same columns, in the same order, as FEEDBACK_COLUMNS in R/config.R.
  const FEEDBACK_COLUMNS = [
    "PMID", "curator_id", "overall_verdict", "comment", "timestamp", "bioanalyzer_version"
  ];
  // GitHub answers with an error page when the new-issue link gets much longer.
  const MAX_ISSUE_URL = 8000;

  // Quote every cell, and stop spreadsheets from running text as a formula:
  // a cell starting with = + - @ (after any spaces) gets a leading apostrophe.
  function csvCell(value) {
    let s = String(value == null ? "" : value).replace(/[\r\n]+/g, " ");
    if (/^\s*[=+\-@]/.test(s) || /^\t/.test(s)) s = "'" + s;
    return '"' + s.replace(/"/g, '""') + '"';
  }

  function buildCsv(feedback) {
    return FEEDBACK_COLUMNS.join(",") + "\n" +
      FEEDBACK_COLUMNS.map(col => csvCell(feedback[col])).join(",") + "\n";
  }

  // Returns [{ field, message }], in form order; empty when it can be sent.
  function validate(feedback) {
    const errors = [];
    if (!/^[1-9]\d{0,8}$/.test(feedback.PMID)) {
      errors.push({ field: "fb_pmid", message: "Enter a PMID (digits only)." });
    }
    if (VERDICTS.indexOf(feedback.overall_verdict) === -1) {
      errors.push({ field: "overall_verdict", message: "Choose a verdict: Curatable, Not curatable or Uncertain." });
    }
    if (!feedback.curator_id) {
      errors.push({ field: "curator_id", message: "Enter your name or initials." });
    }
    return errors;
  }

  function issueUrl(base, csv) {
    const body = "Paper feedback from Curator Desk: a verdict and an optional comment on one paper.\n\n" +
      "```csv\n" + csv.trim() + "\n```";
    return base + "?title=" + encodeURIComponent("Curator feedback submission") +
      "&body=" + encodeURIComponent(body);
  }

  // Repo link for a page built without GITHUB_REPO, from where it is served.
  function defaultIssueUrl(location) {
    const host = location.hostname;
    if (host === "waldronlab.io" && location.pathname.indexOf("curator-desk") !== -1) {
      return "https://github.com/waldronlab/curator-desk/issues/new";
    }
    const repo = location.pathname.split("/").filter(Boolean)[0];
    if (host.endsWith(".github.io") && repo && !/\.html$/i.test(repo)) {
      return "https://github.com/" + host.replace(".github.io", "") + "/" + repo + "/issues/new";
    }
    return "";
  }

  function init(doc) {
    const byId = id => doc.getElementById(id);
    const readJson = (id, fallback) => {
      try { return JSON.parse(byId(id).textContent); } catch (_) { return fallback; }
    };
    const config = readJson("curator-config", {});
    const titles = new Map(readJson("curator-table-data", []).map(r => [String(r.PMID), r.Title]));
    const issueBase = config.feedback_issue_url || defaultIssueUrl(root.location);
    const errorEl = byId("feedback-error");
    const statusEl = byId("feedback-status");
    const fields = ["fb_pmid", "overall_verdict", "curator_id"];

    if (config.curator_id_default) byId("curator_id").value = config.curator_id_default;
    byId("bioanalyzer_version").value = config.bioanalyzer_version_default || "";

    function showTitle() {
      const pmid = byId("fb_pmid").value.trim();
      byId("title-prefill").textContent = !pmid ? "No paper chosen yet."
        : titles.has(pmid) ? (titles.get(pmid) || "(no title)")
        : "This PMID is not in the table. You can still send feedback on it.";
    }

    function clearMessages() {
      errorEl.textContent = "";
      statusEl.textContent = "";
      fields.forEach(id => byId(id).removeAttribute("aria-invalid"));
    }

    function readForm() {
      clearMessages();
      const feedback = {
        PMID: byId("fb_pmid").value.trim(),
        curator_id: byId("curator_id").value.trim(),
        overall_verdict: byId("overall_verdict").value,
        comment: byId("comment").value.trim(),
        timestamp: new Date().toISOString(),
        bioanalyzer_version: byId("bioanalyzer_version").value
      };
      const errors = validate(feedback);
      if (!errors.length) return feedback;
      errors.forEach(e => byId(e.field).setAttribute("aria-invalid", "true"));
      errorEl.textContent = errors.map(e => e.message).join(" ");
      byId(errors[0].field).focus();
      return null;
    }

    function resetReview() {
      byId("overall_verdict").value = NOT_REVIEWED;
      byId("comment").value = "";
    }

    byId("fb_pmid").addEventListener("input", showTitle);
    showTitle();

    // "Feedback" buttons in the table (rows are redrawn, so listen above them).
    doc.addEventListener("click", function(evt) {
      const btn = evt.target.closest ? evt.target.closest(".cd-row-feedback") : null;
      if (!btn) return;
      clearMessages();
      byId("fb_pmid").value = btn.getAttribute("data-pmid");
      showTitle();
      byId("feedback-form-section").scrollIntoView({ block: "start" });
      byId("overall_verdict").focus({ preventScroll: true });
    });

    byId("btn-download-csv").addEventListener("click", function() {
      const feedback = readForm();
      if (!feedback) return;
      const link = doc.createElement("a");
      link.href = URL.createObjectURL(new Blob([buildCsv(feedback)], { type: "text/csv;charset=utf-8" }));
      link.download = "curator_feedback_" + feedback.PMID + ".csv";
      link.click();
      setTimeout(() => URL.revokeObjectURL(link.href), 1000);
      statusEl.textContent = "Downloaded " + link.download + ".";
      resetReview();
    });

    byId("btn-submit-review").addEventListener("click", function() {
      const feedback = readForm();
      if (!feedback) return;
      if (!issueBase) {
        errorEl.textContent = "This copy of the page has no GitHub repository set. Use Download CSV instead.";
        return;
      }
      const url = issueUrl(issueBase, buildCsv(feedback));
      if (url.length > MAX_ISSUE_URL) {
        errorEl.textContent = "The comment is too long to send through GitHub. Shorten it, or use Download CSV.";
        return;
      }
      const tab = root.open(url, "_blank");
      if (tab) tab.opener = null;
      const link = doc.createElement("a");
      link.href = url;
      link.target = "_blank";
      link.rel = "noopener";
      link.textContent = tab ? "Open it again" : "Open the GitHub issue";
      statusEl.textContent = tab
        ? "GitHub opened in a new tab. Press Create there to send your feedback. "
        : "Your browser blocked the new tab. ";
      statusEl.appendChild(link);
      if (tab) resetReview();
    });
  }

  if (typeof module !== "undefined" && module.exports) {
    module.exports = { FEEDBACK_COLUMNS, csvCell, buildCsv, validate, issueUrl, defaultIssueUrl };
  }
  if (root.document) init(root.document);
})(typeof window !== "undefined" ? window : globalThis);
