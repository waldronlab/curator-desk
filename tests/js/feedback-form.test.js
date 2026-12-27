const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const F = require("../../js/feedback-form.js");

const good = {
  PMID: "123", curator_id: "RO", overall_verdict: "Curatable", comment: "",
  timestamp: "2026-01-01T00:00:00.000Z", bioanalyzer_version: "1.0.0"
};
const errorFields = change => F.validate({ ...good, ...change }).map(e => e.field);

test("columns match FEEDBACK_COLUMNS in R/config.R", () => {
  const config = fs.readFileSync(path.join(__dirname, "../../R/config.R"), "utf8");
  const block = config.match(/FEEDBACK_COLUMNS <- c\(([^)]*)\)/)[1];
  assert.deepEqual(F.FEEDBACK_COLUMNS, [...block.matchAll(/"([^"]+)"/g)].map(m => m[1]));
});

test("Not reviewed, a bad PMID or no name cannot be sent", () => {
  assert.deepEqual(errorFields({}), []);
  assert.deepEqual(errorFields({ overall_verdict: "Not reviewed" }), ["overall_verdict"]);
  assert.deepEqual(errorFields({ overall_verdict: "" }), ["overall_verdict"]);
  assert.deepEqual(errorFields({ PMID: "12a" }), ["fb_pmid"]);
  assert.deepEqual(errorFields({ curator_id: "" }), ["curator_id"]);
});

test("cells are quoted, kept on one line and safe from formulas", () => {
  assert.equal(F.csvCell('a "b", c\nd'), '"a ""b"", c d"');
  for (const s of ["=1+1", "+1", "-1", "@x", "  =1", "\n=1", "\tx"]) {
    assert.match(F.csvCell(s), /^"'/, JSON.stringify(s));
  }
  assert.equal(F.csvCell("p = 0.05"), '"p = 0.05"');
  assert.equal(F.buildCsv(good).split("\n").length, 3);
});

test("the issue link carries the CSV", () => {
  const url = new URL(F.issueUrl("https://github.com/o/r/issues/new", F.buildCsv(good)));
  assert.match(url.searchParams.get("title"), /curator feedback/i);
  assert.ok(url.searchParams.get("body").includes(F.buildCsv(good).trim()));
});
