# Feedback rows for local use (scripts, Shiny). The published site is static and
# builds the same CSV in js/feedback-form.js; keep the two in step.

#' Stop a spreadsheet from running a cell as a formula: text starting with
#' = + - @ (after any spaces) or a control character gets a leading apostrophe.
csv_safe <- function(x) {
  x <- as.character(x)
  x[is.na(x)] <- ""
  risky <- grepl("^[[:space:]]*[=+@-]|^[\t\r\n]", x)
  x[risky] <- paste0("'", x[risky])
  x
}

#' Load feedback from parquet then csv; empty data.frame with schema if missing
load_feedback <- function() {
  schema <- FEEDBACK_COLUMNS
  if (file.exists(FEEDBACK_PARQUET) && requireNamespace("arrow", quietly = TRUE)) {
    tryCatch(
      return(as.data.frame(arrow::read_parquet(FEEDBACK_PARQUET))),
      error = function(e) message("Failed to load ", FEEDBACK_PARQUET, ": ", e)
    )
  }
  if (file.exists(FEEDBACK_CSV)) {
    tryCatch(
      return(read.csv(FEEDBACK_CSV, colClasses = "character", na.strings = character(0))),
      error = function(e) message("Failed to load ", FEEDBACK_CSV, ": ", e)
    )
  }
  as.data.frame(matrix(character(0), nrow = 0, ncol = length(schema),
                       dimnames = list(NULL, schema)), stringsAsFactors = FALSE)
}

#' Persist feedback to CSV and Parquet; ensure schema columns exist
save_feedback <- function(df) {
  dir.create(CONFIG$feedback_dir, showWarnings = FALSE, recursive = TRUE)
  schema <- FEEDBACK_COLUMNS
  for (col in schema) {
    if (!col %in% names(df)) df[[col]] <- ""
  }
  df[] <- lapply(df, csv_safe)
  write.csv(df, FEEDBACK_CSV, row.names = FALSE)
  if (requireNamespace("arrow", quietly = TRUE)) {
    tryCatch(
      arrow::write_parquet(df, FEEDBACK_PARQUET),
      error = function(e) message("Parquet save skipped: ", e)
    )
  }
  invisible(NULL)
}

#' Upsert one row by PMID + curator_id
upsert_feedback <- function(existing, row) {
  schema <- FEEDBACK_COLUMNS
  for (col in schema) {
    if (!col %in% names(existing)) existing[[col]] <- ""
  }
  if (nrow(existing) > 0) {
    match_pmid <- (as.character(existing[["PMID"]]) == as.character(row[["PMID"]]))
    match_curator <- (as.character(existing[["curator_id"]]) == as.character(row[["curator_id"]]))
    mask <- match_pmid & match_curator
    if (any(mask)) {
      for (k in names(row)) {
        if (k %in% names(existing)) existing[[k]][mask] <- row[[k]]
      }
      return(existing)
    }
  }
  new_row <- as.data.frame(row, stringsAsFactors = FALSE)
  for (col in schema) {
    if (!col %in% names(new_row)) new_row[[col]] <- ""
  }
  new_row <- new_row[, schema, drop = FALSE]
  rbind(existing, new_row)
}

#' Build one feedback row as a named character vector. "Not reviewed" is the
#' form's default, not a verdict, so it is refused here too.
feedback_row <- function(pmid, curator_id, overall_verdict, comment,
                         bioanalyzer_version) {
  if (!overall_verdict %in% setdiff(OVERALL_VERDICT_OPTIONS, VERDICT_NOT_REVIEWED)) {
    stop("Choose a verdict: Curatable, Not curatable or Uncertain.")
  }
  c(
    PMID = as.character(pmid),
    curator_id = as.character(curator_id),
    overall_verdict = as.character(overall_verdict),
    comment = as.character(comment),
    timestamp = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
    bioanalyzer_version = as.character(bioanalyzer_version)
  )
}

#' Convert one feedback row to a CSV string (header + one row)
feedback_row_to_csv <- function(row) {
  cells <- gsub("[\r\n]+", " ", row[FEEDBACK_COLUMNS])
  cells <- gsub("\"", "\"\"", csv_safe(cells), fixed = TRUE)
  paste0(
    paste(FEEDBACK_COLUMNS, collapse = ","), "\n",
    paste0("\"", cells, "\"", collapse = ","), "\n"
  )
}
