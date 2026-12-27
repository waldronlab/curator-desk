# Curator Desk

**A searchable list of PubMed papers that are likely to be curatable into [BugSigDB](https://bugsigdb.org).** BioAnalyzer screens abstracts and tags each paper; this site lets people search and filter the result. Built with R, Quarto and DT, and served on **GitHub Pages** (no server).

It is a way to find papers, not a curation tool: nobody enters curation values or ontology terms here.

**Live site:** [https://waldronlab.io/curator-desk/](https://waldronlab.io/curator-desk/)

## Features

- **Ranked table:** papers most likely to report a microbial signature come first, then by confidence, year and PMID. All papers are visible by default. PMIDs link to PubMed.
- **Search:** title, journal, PMID, host, body region, condition category and every tag.
- **Filters:** likely signature, host species, body region, condition category, in BugSigDB, review article and year range. A cell with several values (`gut; mouth`) matches each of them.
- **Paper feedback:** a verdict (Curatable, Not curatable or Uncertain) and an optional comment, sent as a pre-filled **GitHub issue** or downloaded as a CSV.

## Prerequisites

- [R](https://www.r-project.org/) (≥ 4.0)
- [Quarto](https://quarto.org/docs/get-started/) CLI
- R packages: `DT`, `jsonlite`, `knitr`, `rmarkdown`, `testthat` (and `arrow` if you use Parquet)

```bash
Rscript -e 'install.packages(c("DT", "jsonlite", "knitr", "rmarkdown", "testthat", "arrow"), repos = "https://cloud.r-project.org")'
```

## Build locally

From the **repo root** (e.g. `curator-desk/`):

```bash
quarto render
```

Output is written to `docs/`. Open `docs/index.html` in a browser to test.

## Tests

`testthat` covers the R code (loading, normalization, ranking, filter options,
feedback CSV), and Node's built-in test runner covers the filters and the form:

```bash
Rscript tests/testthat.R
node --test tests/js/*.test.js
```

CI runs both before rendering, in both `ci.yml` and `quarto-publish.yml`.

## Data source

The table is built from a single dataset at **render time**:

- **Published site:** BioAnalyzer's candidate papers,
  `https://raw.githubusercontent.com/waldronlab/bioanalyzer-backend/main/data/candidate_papers.csv`
  (set as `CURATOR_DATA_URL` in `.github/workflows/quarto-publish.yml`). The site
  rebuilds daily at 04:00 UTC, and whenever the publish workflow is started with
  a `predictions_ref` (a bioanalyzer-backend branch or commit to read from).
- **Fallback:** if the configured source can't be loaded (e.g. before that file
  exists), the page shows `data/sample.csv` under a "Sample data, not live
  results" banner.
- **Local default:** `data/sample.csv`, 43 real screened papers, with the same banner.
- **Custom:** Set one of:
  - `CURATOR_DATA_PATH` — path to a local CSV/Parquet (e.g. the output of `BioAnalyzer screen -o`).
  - `CURATOR_DATA_URL` — URL to a CSV/Parquet (e.g. raw GitHub URL).

Examples:

```bash
# Use a local file
export CURATOR_DATA_PATH="data/sample.csv"
quarto render

# Use a URL (e.g. raw file from GitHub)
export CURATOR_DATA_URL="https://raw.githubusercontent.com/your-org/your-repo/main/data/candidate_papers.csv"
quarto render
```

To update the table with new data, re-run `quarto render` (or use a CI job that does this and publishes `docs/`).

## CI and deployment

- **CI (`.github/workflows/ci.yml`)** runs on every **pull request** and **push** to `main`: builds the site with Quarto, installs R dependencies (with cache), and checks that `docs/index.html` is produced. Use it as a **required status check** so PRs must pass before merge: **Settings → Branches → Branch protection rules** for `main` → Require status checks → select **"Build & validate"**.
- **Deploy (`.github/workflows/quarto-publish.yml`)** runs on **push to `main`**, daily, and on request: builds the site, uploads the artifact, and deploys to GitHub Pages. R package caching is enabled to speed up runs.

## Feedback workflow (GitHub Pages only)

This project uses **only GitHub Pages**; no other platform (e.g. Vercel) is required.

1. **Readers** press **Feedback** next to a paper (or type its PMID), choose a verdict and click **Submit feedback**. "Not reviewed" is the starting value and cannot be sent.
2. A new tab opens on your repo's **new-issue** page with the title and body **pre-filled** (the feedback CSV is in the body). Clicking **Create** on GitHub sends it.
3. **Maintainers review in the issue.**

Optionally, the **GitHub Action** (`.github/workflows/curator-feedback-notify.yml`) runs when an issue whose title contains "Curator feedback" is opened: it posts a short comment on the issue acknowledging the feedback. Review is done directly in the issue (the CSV is in the issue body).

**Build-time options:**

- **`GITHUB_REPO`** — repo URL (e.g. `https://github.com/owner/repo`) so Submit feedback opens the correct new-issue page. Set in your deploy workflow or locally before `quarto render`.
- **`BIOANALYZER_VERSION`** (default `1.0.0`) — version recorded with the feedback.
- **`CURATOR_ID`** (default empty) — pre-fills the name field, for local builds.

## File layout

```
curator-desk/
  _quarto.yml               # Quarto project, output-dir: docs
  index.qmd                 # The page: filters, table, feedback form
  R/
    config.R                # Candidate-paper columns, filters, feedback columns
    data.R                  # Loading, normalizing, ranking, filter options
    feedback.R              # Same feedback CSV for local use (the site builds it in JS)
  js/
    candidate-table.js      # Filters and cell rendering
    feedback-form.js        # Feedback form: checks, CSV, GitHub issue
  tests/                    # testthat/ (R) and js/ (Node)
  data/sample.csv           # Sample shown when no live file is available
  docs/                     # Rendered output (not tracked)
```

## Data format

One row per PMID, UTF-8, with a header. The columns are bioanalyzer-backend's `data/candidate_papers.csv`; [SPEC.md](SPEC.md) describes each one.

- Several values in one cell are joined with `"; "`.
- yes/no columns hold `yes`, `no`, or nothing. Blank means **unknown** and is shown that way, never as "no".
- Only `PMID` is required. Missing columns are shown as unknown; `BioAnalyzer screen -o` leaves out `In BugSigDB`.
- Feedback columns: `PMID`, `curator_id`, `overall_verdict`, `comment`, `timestamp`, `bioanalyzer_version`.
