# Tests for R/config.R - sourced by tests/testthat.R.

test_that("CANDIDATE_COLUMNS matches bioanalyzer-backend's candidate_papers.csv", {
  sample <- test_path("..", "..", "data", "sample.csv")
  header <- names(read.csv(sample, check.names = FALSE, nrows = 1))
  expect_equal(header, CANDIDATE_COLUMNS)
})

test_that("search and filter columns exist in the candidate list", {
  expect_true(all(SEARCH_COLUMNS %in% CANDIDATE_COLUMNS))
  expect_true(all(names(FILTER_COLUMNS) %in% CANDIDATE_COLUMNS))
})

test_that("feedback is a paper verdict and comment only", {
  expect_equal(FEEDBACK_COLUMNS, c(
    "PMID", "curator_id", "overall_verdict", "comment",
    "timestamp", "bioanalyzer_version"
  ))
})

test_that("the default verdict is Not reviewed", {
  expect_equal(OVERALL_VERDICT_OPTIONS[1], VERDICT_NOT_REVIEWED)
  expect_setequal(
    OVERALL_VERDICT_OPTIONS,
    c("Not reviewed", "Curatable", "Not curatable", "Uncertain")
  )
})
