# Tests for R/feedback.R - sourced by tests/testthat.R.

test_that("feedback_row builds the contract's columns in order", {
  row <- feedback_row(123, "RO", "Curatable", "ok", "1.0.0")
  expect_equal(names(row), FEEDBACK_COLUMNS)
  expect_equal(row[["PMID"]], "123")
})

test_that("feedback_row refuses Not reviewed and unknown verdicts", {
  expect_error(feedback_row(123, "RO", "Not reviewed", "", "1.0.0"), "Choose a verdict")
  expect_error(feedback_row(123, "RO", "Maybe", "", "1.0.0"), "Choose a verdict")
})

test_that("feedback CSV quotes text and neutralizes formulas", {
  row <- feedback_row(123, "=cmd()", "Uncertain", "a \"b\", c\n  +1", "1.0.0")
  csv <- feedback_row_to_csv(row)
  back <- read.csv(text = csv, colClasses = "character")
  expect_equal(nrow(back), 1)
  expect_equal(back$curator_id, "'=cmd()")
  expect_equal(back$comment, "a \"b\", c   +1")
  expect_equal(csv_safe(c("=1", " +1", "-x", "@a", "\tx", "ok", NA)),
               c("'=1", "' +1", "'-x", "'@a", "'\tx", "ok", ""))
})
