# Loading, normalizing and ranking the candidate-paper list.
# Assumes config.R is loaded.

#' Normalize a yes/no column to "yes", "no" or "" (unknown).
#' Anything unrecognized is unknown, never "no".
normalize_yes_no <- function(x) {
  v <- tolower(trimws(as.character(x)))
  out <- rep("", length(v))
  out[v %in% c("yes", "true", "t", "1")] <- "yes"
  out[v %in% c("no", "false", "f", "0")] <- "no"
  out
}

#' Split one multi-value column into a list of character vectors.
split_values <- function(x) {
  lapply(strsplit(as.character(x), MULTI_VALUE_SEP, fixed = TRUE), function(v) {
    v <- trimws(v)
    unique(v[nzchar(v)])
  })
}

#' Options for one drop-down filter: each single value with its paper count,
#' most common first, then blank cells. yes/no columns keep yes before no.
filter_options <- function(df, col) {
  values <- split_values(df[[col]])
  present <- as.character(unlist(values))
  yes_no <- col %in% YES_NO_COLUMNS
  value <- if (yes_no) intersect(c("yes", "no"), present) else sort(unique(present))
  n <- vapply(value, function(v) sum(present == v), integer(1), USE.NAMES = FALSE)
  out <- data.frame(
    value = value,
    label = if (yes_no) ifelse(value == "yes", "Yes", "No") else value,
    n = n,
    stringsAsFactors = FALSE
  )
  if (!yes_no) out <- out[order(-out$n), , drop = FALSE]
  n_blank <- sum(lengths(values) == 0)
  if (n_blank > 0) {
    out <- rbind(out, data.frame(
      value = BLANK_FILTER_VALUE,
      label = if (yes_no) "Unknown" else "Not tagged",
      n = n_blank, stringsAsFactors = FALSE
    ))
  }
  out
}

#' Order papers for reading: likely signature yes, then unknown, then no;
#' within each, highest confidence, then newest, then highest PMID.
rank_papers <- function(df) {
  if (!nrow(df)) return(df)
  likely <- match(df[["Likely signature"]], c("yes", "", "no"))
  df <- df[order(
    likely, -df[["Signature confidence"]], -df$Year, -df$PMID,
    na.last = TRUE
  ), , drop = FALSE]
  rownames(df) <- NULL
  df
}

#' Serialize to JSON that is safe inside an inline <script> block. Paper text
#' containing "</script>" or "<!--" would otherwise end or derail the block.
json_for_script <- function(x, ...) {
  json <- as.character(jsonlite::toJSON(x, ...))
  json <- gsub("<", "\\u003c", json, fixed = TRUE)
  json <- gsub(">", "\\u003e", json, fixed = TRUE)
  gsub("&", "\\u0026", json, fixed = TRUE)
}

#' Guard against SSRF when CURATOR_DATA_URL/CURATOR_DATA_PATH points at a
#' URL (mirrors the Python side's app/utils/url_safety.py - that one does a
#' real DNS resolution + IP classification; base R has no portable,
#' dependency-free equivalent, so this is a hostname-pattern check instead.
#' Narrower than the Python guard (a DNS-rebinding host wouldn't be caught)
#' but still blocks the obvious cases, and the threat model here is lower:
#' this URL comes from an operator-set env var, not a live request param.
assert_public_host <- function(url) {
  host <- sub("^https?://([^/:]+).*$", "\\1", url, ignore.case = TRUE)
  if (!nzchar(host) || identical(host, url))
    stop("Could not parse hostname from URL: ", url)
  host_lower <- tolower(host)
  private_patterns <- c(
    "^localhost$", "^127\\.", "^10\\.", "^192\\.168\\.",
    "^172\\.(1[6-9]|2[0-9]|3[0-1])\\.",
    "^169\\.254\\.", "^0\\.0\\.0\\.0$", "^\\[?::1\\]?$",
    "\\.local$", "^metadata\\.google\\.internal$"
  )
  if (any(vapply(private_patterns, grepl, logical(1), x = host_lower))) {
    stop("Refusing to fetch from non-public host: ", host)
  }
  invisible(TRUE)
}

#' Load CSV or Parquet from path or URL; returns empty data.frame on failure
load_data <- function(path) {
  if (!length(path) || !nzchar(trimws(path))) return(data.frame())
  path <- trimws(path)
  is_url <- grepl("^https?://", path)
  if (is_url) {
    ok <- tryCatch({
      assert_public_host(path)
      TRUE
    }, error = function(e) {
      message("Refusing to load ", path, ": ", conditionMessage(e))
      FALSE
    })
    if (!ok) return(data.frame())
  }
  if (!is_url && !file.exists(path))
    return(data.frame())
  ext <- tolower(tools::file_ext(gsub("\\?.*", "", path)))
  if (ext == "csv") {
    tryCatch(
      # All text, and only empty cells are blank: guessing types would turn a
      # tag column of "NA" or "T" into missing values or logicals.
      read.csv(path, colClasses = "character", na.strings = character(0),
               check.names = FALSE, encoding = "UTF-8"),
      error = function(e) {
        message("Failed to load ", path, ": ", conditionMessage(e))
        data.frame()
      }
    )
  } else if (ext %in% c("parquet", "pq")) {
    if (!requireNamespace("arrow", quietly = TRUE))
      stop("Install package 'arrow' to read Parquet files.")
    tryCatch(
      as.data.frame(arrow::read_parquet(path)),
      error = function(e) {
        message("Failed to load ", path, ": ", conditionMessage(e))
        data.frame()
      }
    )
  } else {
    data.frame()
  }
}

#' Normalize the candidate list: integer PMID and Year, numeric confidence,
#' yes/no/unknown flags, one row per PMID, ranked. Columns missing from the
#' file (`BioAnalyzer screen -o` leaves out "In BugSigDB") are added blank.
normalize_dataset <- function(df) {
  if (!nrow(df)) return(df)
  if (!"PMID" %in% names(df)) return(data.frame())
  # suppressWarnings(), not tryCatch(warning = ...): a tryCatch warning
  # handler replaces the *entire* vectorized result with a single NA the
  # moment any one element fails to parse, dropping every row because of one
  # malformed PMID.
  df$PMID <- suppressWarnings(as.integer(as.numeric(df$PMID)))
  df <- df[!is.na(df$PMID), , drop = FALSE]
  if (!nrow(df)) return(df)
  dupe_mask <- duplicated(df$PMID)
  if (any(dupe_mask)) {
    warning(
      sprintf(
        "Dropped %d duplicate-PMID row(s); keeping the first occurrence of each PMID.",
        sum(dupe_mask)
      )
    )
    df <- df[!dupe_mask, , drop = FALSE]
  }

  absent <- setdiff(CANDIDATE_COLUMNS, names(df))
  if (length(setdiff(absent, "In BugSigDB"))) {
    message("Columns missing from the candidate list, shown as unknown: ",
            paste(absent, collapse = ", "))
  }
  for (col in absent) df[[col]] <- ""
  df <- df[, CANDIDATE_COLUMNS, drop = FALSE]

  for (col in YES_NO_COLUMNS) df[[col]] <- normalize_yes_no(df[[col]])
  df$Year <- suppressWarnings(as.integer(df$Year))
  df[["Signature confidence"]] <- suppressWarnings(as.numeric(df[["Signature confidence"]]))
  text_cols <- setdiff(CANDIDATE_COLUMNS, c("PMID", "Year", "Signature confidence"))
  for (col in text_cols) {
    v <- trimws(as.character(df[[col]]))
    v[is.na(v)] <- ""
    df[[col]] <- v
  }
  rank_papers(df)
}

#' Load the table's dataset: CURATOR_DATA_URL, else CURATOR_DATA_PATH, else
#' the bundled sample. If the configured source yields no rows (e.g. the
#' BioAnalyzer candidate list hasn't been published yet, or the fetch
#' failed), fall back to the sample so the site isn't blank; `fallback_from`
#' records what failed, and `is_sample` tells the page to label the rows as
#' sample data rather than live results.
load_curator_data <- function(url = Sys.getenv("CURATOR_DATA_URL", ""),
                              path = Sys.getenv("CURATOR_DATA_PATH", ""),
                              sample = file.path("data", "sample.csv")) {
  source <- trimws(url)
  if (!nzchar(source)) source <- trimws(path)
  if (!nzchar(source)) source <- sample
  df <- normalize_dataset(load_data(source))
  if (nrow(df) == 0 && !identical(source, sample)) {
    message("No rows loaded from ", source, "; showing ", sample, " instead")
    return(list(
      df = normalize_dataset(load_data(sample)),
      source = sample,
      fallback_from = source,
      is_sample = TRUE
    ))
  }
  list(
    df = df,
    source = source,
    fallback_from = NULL,
    is_sample = identical(source, sample)
  )
}

#' Print HTML from a results='asis' chunk as a raw block, so Quarto doesn't
#' read it (or paper text inside it) as Markdown.
cat_html <- function(...) {
  cat("\n```{=html}\n", ..., "\n```\n", sep = "")
}
