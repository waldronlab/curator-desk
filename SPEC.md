# Curator Desk — Specification

curator-desk helps people find **PubMed papers that are likely to be curatable into [BugSigDB](https://bugsigdb.org)**. This document describes the current design. Section 9 lists what it replaced.

---

## 1. Purpose

```
PubMed → BioAnalyzer (abstract screening) → candidate_papers.csv → curator-desk → a person reads the paper
```

- **BioAnalyzer** (repository `waldronlab/bioanalyzer-backend`) fetches PubMed records, screens abstracts with an LLM and writes one row of flags and tags per paper.
- **curator-desk** (this repository) is a static page that ranks, searches and filters those rows.

**The rule for every change:** does it help someone find or filter papers worth curating? If it only makes a final curation value more exact, leave it out.

### Goals

- High recall: surface as many curatable papers as possible and accept some false alarms.
- Let people narrow the list by topic, for example "early life, mouth, not yet in BugSigDB, since 2020".
- Show whether a paper is already in BugSigDB, and say so when that is not known.
- Collect a simple verdict per paper, to improve the screening.

### Non-goals

- **Curation.** Values, signatures and ontology terms are entered in BugSigDB, never here.
- Pre-filled curation values, ontology IDs, or per-field checks of BioAnalyzer's output.
- Storing full text or parsing PDFs.

## 2. Page

One page, built with Quarto and DT ([index.qmd](index.qmd)): summary counts, filters, the table, and the paper feedback form.

## 3. Input: `candidate_papers.csv`

UTF-8 CSV with a header and one row per PMID. Column names are exact and are a contract with bioanalyzer-backend; `CANDIDATE_COLUMNS` in [R/config.R](R/config.R) lists them.

| Column | Meaning |
|--------|---------|
| `PMID` | PubMed ID; unique key and the only required column |
| `Title`, `Year`, `Journal`, `Publication types` | From PubMed |
| `Is review` | yes / no |
| `Likely signature` | yes / no. The main flag, set for high recall |
| `Signature confidence` | 0 to 1; blank if none |
| `In BugSigDB` | yes / no; blank when the BugSigDB list could not be loaded |
| `Host species` | Host names, e.g. `Homo sapiens` |
| `Body regions`, `Condition categories` | Fixed coarse keys, defined in bioanalyzer-backend's `app/normalization/coarse_levels.py` |
| `Body site tags`, `Condition tags`, `Host species tags` | Words from the abstract, for searching |
| `Sample sources` | Where samples came from, e.g. `human` |
| `Condition tags (taxa differ)` | The conditions for which the abstract reports differing taxa |
| `Signature in abstract` | yes / no. A stricter flag than `Likely signature` |

Rules:

- Several values in a cell are joined with `"; "`.
- A blank yes/no cell means **unknown**. It is never shown or counted as "no".
- `BioAnalyzer screen -o` writes the file without `In BugSigDB`. Any missing column is treated as blank.
- Rows without a numeric PMID are dropped. For a repeated PMID the first row is kept.

**Source.** `CURATOR_DATA_URL`, else `CURATOR_DATA_PATH`, else `data/sample.csv`. If the configured source gives no rows, the page shows the sample. Whenever the sample is shown, a banner says it is sample data and not live results.

## 4. Which papers are in the list

### 4.1 Scope

BioAnalyzer decides which papers it screens. curator-desk shows every row it is given, including reviews, unlikely papers and papers already in BugSigDB.

### 4.2 Status of the search below

The query is a draft kept for reference. The query actually in use is set in bioanalyzer-backend.

### 4.3 Draft PubMed Search Strategy

**Goal**: Broad discovery search to find most studies suitable for BugSigDB analysis without excessive false positives.

**Strategy Design**: Based on analysis of BugSigDB full_dump.csv (~1,836 unique studies, 12K signatures):
- Covers all host species (mammals, fish, plants, invertebrates)
- Covers all body sites (gut, oral, skin, environmental)
- Covers all sequencing strategies (16S, WMS, ITS, amplicon)
- Focuses on studies reporting microbial community composition or differential abundance
- Uses MeSH terms for precision and consistency

**Recommended PubMed Search Query**:

```
(
  ("Microbiota"[MeSH] OR "Gastrointestinal Microbiome"[MeSH] OR
   microbiome[Title/Abstract] OR microbiota[Title/Abstract] OR
   "microbial community"[Title/Abstract] OR "microbial communities"[Title/Abstract] OR
   "bacterial community"[Title/Abstract] OR "bacterial communities"[Title/Abstract])
  AND
  ("Sequence Analysis, DNA"[MeSH] OR "High-Throughput Nucleotide Sequencing"[MeSH] OR
   "Metagenomics"[MeSH] OR metagenomics[Title/Abstract] OR metagenome[Title/Abstract] OR
   "16S rRNA"[Title/Abstract] OR "16S ribosomal RNA"[Title/Abstract] OR
   "ITS"[Title/Abstract] OR "internal transcribed spacer"[Title/Abstract] OR
   "amplicon sequencing"[Title/Abstract] OR "shotgun sequencing"[Title/Abstract] OR
   "next-generation sequencing"[Title/Abstract] OR "whole genome sequencing"[Title/Abstract])
  AND
  (abundance[Title/Abstract] OR composition[Title/Abstract] OR
   diversity[Title/Abstract] OR dysbiosis[Title/Abstract] OR
   enriched[Title/Abstract] OR depleted[Title/Abstract] OR
   "community structure"[Title/Abstract] OR profiling[Title/Abstract])
)
NOT
(review[Publication Type] OR "systematic review"[Title/Abstract] OR
 "meta-analysis"[Publication Type] OR "meta-analysis"[Title/Abstract] OR
 protocol[Title] OR editorial[Publication Type] OR
 "methods paper"[Title/Abstract])
```

**Search Components**:

1. **Microbiome Concepts** (MeSH + Keywords):
   - **MeSH Terms**:
     - `Microbiota` - MeSH for microbial communities
     - `Gastrointestinal Microbiome` - specific GI microbiome term
   - **Free Text**: microbiome, microbiota, microbial/bacterial community
   - Rationale: Captures all host-associated and environmental microbiome studies

2. **Sequencing Methods** (MeSH + Keywords):
   - **MeSH Terms**:
     - `Sequence Analysis, DNA` - broad DNA sequencing term
     - `High-Throughput Nucleotide Sequencing` - NGS methods
     - `Metagenomics` - metagenomic sequencing
   - **Free Text**: 16S (80% of BugSigDB), metagenomics (15%), ITS, amplicon, shotgun, WGS
   - Rationale: Covers all sequencing strategies found in BugSigDB

3. **Analysis/Results Indicators**:
   - Terms indicating compositional or differential abundance analysis
   - abundance, composition, diversity (most common analysis terms)
   - dysbiosis (disease-associated changes)
   - enriched/depleted (differential abundance language)
   - community structure, profiling (descriptive analyses)
   - Rationale: Studies must report actual microbial data, not just describe methods

4. **Exclusions**:
   - Reviews, meta-analyses (no original data)
   - Protocols in title (methods-only papers)
   - Editorials (commentary only)
   - Note: Retains case-control, longitudinal, experimental studies

**Search Characteristics**:

- **Host coverage**: All organisms (no host restrictions)
  - Humans (78% of BugSigDB), mice (11%), rats (3%), fish, livestock, plants
- **Body site coverage**: All anatomical sites
  - Feces (63%), oral (7%), vaginal, skin, respiratory, etc.
- **Study design coverage**: All designs
  - Case-control, longitudinal, cross-sectional, experimental
- **Sequencing coverage**: All platforms
  - 16S rRNA, WMS, ITS, amplicon variants

**Expected Performance**:

Based on BugSigDB characteristics:
- **Estimated recall**: 80-90% of curatable studies
  - Misses: Non-standard terminology, methods-only sections
- **Estimated precision**: 40-60% for curator-desk triage
  - False positives: Description studies, methods development, non-differential results
- **Acceptable tradeoff**: Optimized for recall (discovery) over precision (filtered by curator review)

**Common False Positives** (acceptable for triage):
- Methods benchmarking papers (comparing extraction protocols)
- Population surveys without case-control comparison
- Time-series describing normal variation
- Studies measuring but not emphasizing microbial differences

**Common False Negatives** (difficult to capture):
- Papers using "flora" instead of "microbiota" (older terminology)
- Studies with differential abundance only in supplementary materials
- Papers focused on host phenotype with microbiome as secondary measure
- Non-English abstracts with English title only

**Validation Approach**:

To test search effectiveness:
1. Sample 200 random PMIDs from BugSigDB
2. Run search and calculate: `recall = (PMIDs found) / 200`
3. Sample 200 papers from search results not in BugSigDB
4. Manual review: `precision = (curatable) / 200`
5. Target: recall ≥80%, precision ≥40%

**Search Refinement Options**:

*To increase recall (find more studies):*
- Remove analysis indicators (Concept 3)
- Add older terminology: `OR flora[Title/Abstract]`
- Add ITS2, 18S for fungal/eukaryotic studies

*To increase precision (reduce false positives):*
- Add: `AND ("differential abundance"[Title/Abstract] OR "differentially abundant"[Title/Abstract])`
- Add host restrictions: `AND (humans[MeSH] OR animals[MeSH])`
- Add case-control focus: `AND ("case control"[Title/Abstract] OR "cross-sectional"[Title/Abstract])`

*Date filtering (for recent updates):*
```
AND ("2020"[Date - Publication] : "2026"[Date - Publication])
```

*Specific condition targeting (for focused curation):*
```
AND ("Parkinson Disease"[MeSH] OR "Inflammatory Bowel Diseases"[MeSH] OR
     "Obesity"[MeSH] OR "COVID-19"[MeSH])
```

**Alternative Searches**:

**Ultra-Broad Search** (Maximum Recall, ~95%):
```
("Microbiota"[MeSH] OR microbiome[Title/Abstract] OR microbiota[Title/Abstract])
AND
("Sequence Analysis, DNA"[MeSH] OR metagenom*[Title/Abstract] OR "16S"[Title/Abstract])
NOT
(review[Publication Type] OR "meta-analysis"[Publication Type])
```

**High-Precision Search** (Stricter, ~60% Precision):
```
("Microbiota"[MeSH] AND
 ("High-Throughput Nucleotide Sequencing"[MeSH] OR "Metagenomics"[MeSH])
 AND "differential abundance"[Title/Abstract])
NOT
(review[Publication Type] OR protocol[Title])
```

---

## 5. Table

**Default order** (`rank_papers()` in [R/data.R](R/data.R)): `Likely signature` yes, then unknown, then no; within each, `Signature confidence` descending, `Year` descending, `PMID` descending.

**Default view:** all papers, likely ones first. No filter is on.

**Search** looks in title, journal, PMID, host species, body regions, condition categories and all tag columns. It does not look in year, confidence or the yes/no columns, which have filters.

**Filters** ([js/candidate-table.js](js/candidate-table.js)): likely signature, host species, body region, condition category, in BugSigDB, review article, and year from/to.

- Filters on different columns combine with AND.
- A choice matches one whole value in a cell: `gut; mouth` matches `gut` and `mouth`.
- Each option shows its paper count. Blank cells have their own option, "Not tagged" or "Unknown".
- A year range leaves out papers with no year.

`Publication types` and `Signature in abstract` are in the file but not in the table.

**Phones:** below 700 px each row becomes a card with its column names. On wider screens the table scrolls sideways inside its own area, which can be focused and scrolled by keyboard.

**Size:** all rows are in the HTML file, so page weight grows with the list.

## 6. Paper feedback

The only thing a person enters. Columns (`FEEDBACK_COLUMNS` in [R/config.R](R/config.R)):

| Column | Value |
|--------|-------|
| `PMID` | Digits only; need not be in the table |
| `curator_id` | Name or initials |
| `overall_verdict` | Curatable, Not curatable or Uncertain |
| `comment` | Optional free text, up to 2000 characters |
| `timestamp` | ISO 8601 |
| `bioanalyzer_version` | Set at build time |

- The form starts at **Not reviewed**, which is not a verdict: it can be neither submitted nor downloaded.
- **Submit feedback** opens a pre-filled GitHub issue with the CSV in a code block. The person presses Create on GitHub. [curator-feedback-notify.yml](.github/workflows/curator-feedback-notify.yml) then posts an acknowledgement.
- **Download CSV** saves the same row as a file.
- Every CSV cell is quoted. A cell that a spreadsheet could run as a formula (starting with `=`, `+`, `-` or `@`) gets a leading apostrophe.

## 7. Safety of paper text

Titles and tags come from outside sources and an LLM, so they are treated as untrusted: DT escapes cells, inline JSON goes through `json_for_script()`, and the form writes text with `textContent`.

## 8. Build and deployment

- [ci.yml](.github/workflows/ci.yml): R tests, JavaScript tests and a render, on pull requests and pushes to `main`.
- [quarto-publish.yml](.github/workflows/quarto-publish.yml): the same checks, then deploys `docs/` to GitHub Pages. Runs on pushes to `main`, daily at 04:00 UTC, and on request with an optional `predictions_ref` (bioanalyzer-backend branch or commit).
- `docs/` is not committed.
- Build settings: `CURATOR_DATA_URL`, `CURATOR_DATA_PATH`, `GITHUB_REPO`, `BIOANALYZER_VERSION`, `CURATOR_ID`.

See [README.md](README.md) for commands.

## 9. Superseded designs

Earlier versions of this document described the features below. They were **removed on purpose**; do not bring them back without a new decision. Git history has the full text.

| Removed | Why |
|---------|-----|
| Field values with PRESENT / PARTIALLY_PRESENT / ABSENT status columns | Exact values are curation work. Replaced by coarse regions, categories and tags for filtering |
| Priority Score (number of complete fields) | Measured completeness, not whether a paper is curatable. Replaced by the ranking in section 5 |
| "Show only papers reporting differential abundance" on by default | Hid papers. Replaced by ranking and an optional filter |
| Ontology ID columns and the mapping picker | Ontology terms are chosen in BugSigDB |
| Ground-truth labels and "was BioAnalyzer correct?" per field (`pred__*`, `true__*`, `col_feedback__*`) | Replaced by one verdict per paper |
| Pre-filling or importing into BugSigDB | Not a curation tool |
