const test = require("node:test");
const assert = require("node:assert");
const T = require("../../js/candidate-table.js");

const BLANK = "__blank__";
const row = {
  PMID: 1, Year: 2020, "Body regions": "gut; mouth",
  "Condition categories": "metabolic disease; pregnancy, birth or early life",
  "In BugSigDB": ""
};
const match = (values, extra) => T.rowMatches(row, { values, ...extra }, BLANK);

test("a multi-value cell matches each single value, not part of one", () => {
  assert.ok(match({ "Body regions": "gut" }));
  assert.ok(match({ "Body regions": "mouth" }));
  assert.ok(!match({ "Body regions": "skin" }));
  assert.ok(!match({ "Condition categories": "disease" }));
  assert.ok(match({ "Condition categories": "pregnancy, birth or early life" }));
});

test("filters on several columns combine with AND", () => {
  assert.ok(match({ "Body regions": "gut", "Condition categories": "metabolic disease" }));
  assert.ok(!match({ "Body regions": "gut", "Condition categories": "cancer" }));
});

test("a blank cell matches only the blank choice, never no", () => {
  assert.ok(match({ "In BugSigDB": BLANK }));
  assert.ok(!match({ "In BugSigDB": "no" }));
  assert.ok(!match({ "Body regions": BLANK }));
});

test("year range is inclusive and leaves out unknown years", () => {
  assert.ok(match({}, { yearFrom: 2020, yearTo: 2020 }));
  assert.ok(!match({}, { yearFrom: 2021 }));
  assert.ok(!match({}, { yearTo: 2019 }));
  assert.ok(!T.rowMatches({ Year: null }, { yearTo: 2030 }, BLANK));
  assert.ok(T.rowMatches({ Year: null }, {}, BLANK));
});

test("renderers show unknown for blanks and link to PubMed", () => {
  assert.match(T.renderYesNo("", "display"), />Unknown</);
  assert.match(T.renderPmid(123, "display"), /href="https:\/\/pubmed\.ncbi\.nlm\.nih\.gov\/123\/"/);
  assert.equal(T.renderPmid(123, "sort"), 123);
});
