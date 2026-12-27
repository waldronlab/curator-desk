# Site configuration and the column contract with bioanalyzer-backend's
# data/candidate_papers.csv (see SPEC.md, section 3).

CONFIG <- list(
  feedback_dir = Sys.getenv("FEEDBACK_DIR", "results"),
  # Not Sys.getenv("USER"): on the CI runner that is "runner", which would be
  # pre-filled for every visitor to the public site.
  curator_id_default = Sys.getenv("CURATOR_ID", ""),
  bioanalyzer_version_default = Sys.getenv("BIOANALYZER_VERSION", "1.0.0"),
  # Base URL for new issue; Submit review opens this with title and body pre-filled
  feedback_issue_url = if (nzchar(trimws(Sys.getenv("GITHUB_REPO", ""))))
    paste0(trimws(Sys.getenv("GITHUB_REPO")), "/issues/new")
  else ""
)
FEEDBACK_CSV <- file.path(CONFIG$feedback_dir, "curator_feedback.csv")
FEEDBACK_PARQUET <- file.path(CONFIG$feedback_dir, "curator_feedback.parquet")

# Every column of candidate_papers.csv, in file order.
CANDIDATE_COLUMNS <- c(
  "PMID", "Title", "Year", "Journal", "Publication types", "Is review",
  "Likely signature", "Signature confidence", "In BugSigDB", "Host species",
  "Body regions", "Condition categories", "Body site tags", "Condition tags",
  "Host species tags", "Sample sources", "Condition tags (taxa differ)",
  "Signature in abstract"
)

# "yes", "no", or "" = unknown.
YES_NO_COLUMNS <- c(
  "Is review", "Likely signature", "In BugSigDB", "Signature in abstract"
)

# Several values per cell, joined with this separator.
MULTI_VALUE_SEP <- "; "

# Columns the search box looks in. Year, confidence and the yes/no columns
# have their own filters; searching them would only add noise ("no", "20").
SEARCH_COLUMNS <- c(
  "PMID", "Title", "Journal", "Host species", "Body regions",
  "Condition categories", "Body site tags", "Condition tags",
  "Host species tags", "Sample sources", "Condition tags (taxa differ)"
)

# Drop-down filters above the table: column -> label.
FILTER_COLUMNS <- c(
  "Likely signature" = "Likely signature",
  "Host species" = "Host species",
  "Body regions" = "Body region",
  "Condition categories" = "Condition category",
  "In BugSigDB" = "In BugSigDB",
  "Is review" = "Review article"
)

# Filter value that selects blank cells (js/candidate-table.js reads it from
# the page config).
BLANK_FILTER_VALUE <- "__blank__"

# Paper-level feedback is the only thing a person enters: no extracted values,
# no per-field checks, no ontology terms.
FEEDBACK_COLUMNS <- c(
  "PMID", "curator_id", "overall_verdict", "comment",
  "timestamp", "bioanalyzer_version"
)

# The first option is the default and is not a verdict: it cannot be submitted.
VERDICT_NOT_REVIEWED <- "Not reviewed"
OVERALL_VERDICT_OPTIONS <- c(
  VERDICT_NOT_REVIEWED, "Curatable", "Not curatable", "Uncertain"
)
