# Tests for R/data.R - sourced by tests/testthat.R.

test_that("assert_public_host blocks private/loopback/link-local hosts", {
  expect_error(assert_public_host("http://localhost:8080/data.csv"))
  expect_error(assert_public_host("http://127.0.0.1/admin"))
  expect_error(assert_public_host("http://169.254.169.254/latest/meta-data/"))
  expect_error(assert_public_host("http://192.168.1.1/data.csv"))
  expect_error(assert_public_host("http://10.0.0.5/data.csv"))
  expect_error(assert_public_host("http://172.16.0.1/data.csv"))
  expect_error(assert_public_host("http://internal.local/data.csv"))
  expect_error(assert_public_host("http://metadata.google.internal/"))
})

test_that("assert_public_host allows ordinary public hosts", {
  expect_true(assert_public_host("https://raw.githubusercontent.com/org/repo/main/data.csv"))
  expect_true(assert_public_host("https://example.com/data.csv"))
})

test_that("load_data refuses to fetch from a private-host URL", {
  expect_message(
    df <- load_data("http://127.0.0.1/data.csv"),
    "Refusing to load"
  )
  expect_equal(nrow(df), 0)
})

test_that("load_data returns empty data.frame for a missing path", {
  df <- load_data("/no/such/file.csv")
  expect_equal(nrow(df), 0)
})

test_that("load_data returns empty data.frame for blank/NULL path", {
  expect_equal(nrow(load_data("")), 0)
  expect_equal(nrow(load_data(NULL)), 0)
})

test_that("load_data reads a real CSV file", {
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp))
  write.csv(
    data.frame(PMID = c(1, 2), Title = c("A", "B")),
    tmp, row.names = FALSE
  )
  df <- load_data(tmp)
  expect_equal(nrow(df), 2)
  expect_equal(df$PMID, c("1", "2"))
})

test_that("load_data falls back to empty data.frame on malformed CSV", {
  # A directory named *.csv passes the path/extension checks but can't be
  # opened by read.csv() as a file - reliably exercises the error branch
  # (read.csv() is otherwise very lenient about malformed file contents).
  tmp_dir <- tempfile(fileext = ".csv")
  dir.create(tmp_dir)
  on.exit(unlink(tmp_dir, recursive = TRUE))
  expect_message(
    df <- suppressWarnings(load_data(tmp_dir)),
    "Failed to load"
  )
  expect_equal(nrow(df), 0)
})

test_that("normalize_dataset drops rows with non-numeric PMID", {
  df <- data.frame(
    PMID = c("123", "not-a-pmid", "456"),
    stringsAsFactors = FALSE
  )
  result <- normalize_dataset(df)
  expect_equal(sort(result$PMID), c(123, 456))
})

test_that("normalize_dataset keeps one row per PMID, preferring the first occurrence", {
  df <- data.frame(
    PMID = c("123", "456", "123"),
    Title = c("First version", "Other paper", "Duplicate version"),
    stringsAsFactors = FALSE
  )
  expect_warning(
    result <- normalize_dataset(df),
    "duplicate-PMID"
  )
  expect_equal(nrow(result), 2)
  expect_equal(sort(result$PMID), c(123, 456))
  expect_equal(result$Title[result$PMID == 123], "First version")
})

test_that("normalize_dataset returns empty data.frame when PMID column is missing", {
  df <- data.frame(Title = c("A", "B"), stringsAsFactors = FALSE)
  result <- normalize_dataset(df)
  expect_equal(nrow(result), 0)
})

test_that("normalize_dataset returns input unchanged when already empty", {
  df <- data.frame()
  expect_equal(nrow(normalize_dataset(df)), 0)
})

# A small candidate list; `...` overrides or adds columns.
papers <- function(...) {
  base <- list(PMID = "1")
  extra <- list(...)
  base[names(extra)] <- extra
  suppressMessages(normalize_dataset(
    data.frame(base, check.names = FALSE, stringsAsFactors = FALSE)
  ))
}

test_that("normalize_dataset returns every contract column, blank when absent", {
  df <- papers()
  expect_equal(names(df), CANDIDATE_COLUMNS)
  expect_equal(df[["In BugSigDB"]], "")
})

test_that("a missing In BugSigDB column is normal; other missing columns are reported", {
  full <- as.data.frame(as.list(setNames(rep("1", length(CANDIDATE_COLUMNS)), CANDIDATE_COLUMNS)),
                        check.names = FALSE)
  expect_message(normalize_dataset(full[setdiff(names(full), "In BugSigDB")]), NA)
  expect_message(normalize_dataset(full["PMID"]), "Columns missing")
})

test_that("yes/no columns keep blank as unknown, never no", {
  expect_equal(
    normalize_yes_no(c("yes", "No", "", NA, "TRUE", "0", "maybe")),
    c("yes", "no", "", "", "yes", "no", "")
  )
})

test_that("papers are ranked by flag, confidence, year, then PMID", {
  df <- papers(
    PMID = c("1", "2", "3", "4", "5", "6", "7"),
    `Likely signature` = c("no", "", "yes", "yes", "yes", "yes", "yes"),
    `Signature confidence` = c("1", "", "0.4", "1", "1", "1", ""),
    Year = c("2026", "2026", "2026", "2020", "2021", "2021", "2026")
  )
  expect_equal(df$PMID, c(6L, 5L, 4L, 3L, 7L, 2L, 1L))
})

test_that("filter_options lists single values with counts, and blanks", {
  df <- papers(PMID = c("1", "2", "3"), `Body regions` = c("gut; mouth", "gut", ""))
  opts <- filter_options(df, "Body regions")
  expect_equal(opts$value, c("gut", "mouth", BLANK_FILTER_VALUE))
  expect_equal(opts$n, c(2L, 1L, 1L))
  expect_equal(opts$label[3], "Not tagged")
})

test_that("filter_options calls a blank yes/no cell Unknown", {
  opts <- filter_options(papers(PMID = c("1", "2"), `In BugSigDB` = c("no", "")), "In BugSigDB")
  expect_equal(opts$label, c("No", "Unknown"))
  # No list at all: only Unknown is offered.
  expect_equal(filter_options(papers(), "In BugSigDB")$label, "Unknown")
})

test_that("filter_options handles a tag column with no values at all", {
  expect_equal(filter_options(papers(), "Condition categories")$label, "Not tagged")
})

test_that("json_for_script cannot close the script block and keeps the text", {
  x <- "</script><script>alert(1)</script> & <!-- \u00b5"
  json <- json_for_script(x)
  expect_false(grepl("[<>&]", json))
  expect_equal(jsonlite::fromJSON(json), x)
})

# ---- load_curator_data: configured source, else sample, with fallback ----

# testthat runs from tests/testthat, so point at the project's sample explicitly.
sample_csv <- normalizePath(test_path("..", "..", "data", "sample.csv"))

test_that("load_curator_data uses the sample when nothing is configured", {
  res <- load_curator_data(url = "", path = "", sample = sample_csv)
  expect_equal(res$source, sample_csv)
  expect_null(res$fallback_from)
  expect_true(res$is_sample)
  expect_gt(nrow(res$df), 0)
})

test_that("load_curator_data prefers the URL over the path", {
  csv <- tempfile(fileext = ".csv")
  write.csv(data.frame(PMID = 111, Title = "From path"), csv, row.names = FALSE)
  # A private-host URL is refused, so it loads nothing and falls back to the
  # sample - the path, which would have loaded, was never used.
  res <- suppressMessages(
    load_curator_data(url = "http://127.0.0.1/p.csv", path = csv, sample = sample_csv)
  )
  expect_equal(res$fallback_from, "http://127.0.0.1/p.csv")
  expect_false(111L %in% res$df$PMID)
})

test_that("load_curator_data loads a configured file", {
  csv <- tempfile(fileext = ".csv")
  write.csv(data.frame(PMID = c(111, 222), Title = c("A", "B")), csv, row.names = FALSE)
  res <- load_curator_data(url = "", path = csv, sample = sample_csv)
  expect_equal(res$source, csv)
  expect_false(res$is_sample)
  expect_null(res$fallback_from)
  expect_equal(sort(res$df$PMID), c(111L, 222L))
})

test_that("load_curator_data falls back to the sample when the source has no rows", {
  missing <- file.path(tempdir(), "no-such-predictions.csv")
  expect_message(
    res <- load_curator_data(url = "", path = missing, sample = sample_csv),
    "showing"
  )
  expect_equal(res$fallback_from, missing)
  expect_true(res$is_sample)
  expect_equal(res$source, sample_csv)
  expect_gt(nrow(res$df), 0)
})
