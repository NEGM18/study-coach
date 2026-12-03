# Data card — topics (Model C: Lecture Topic Classifier)

| Field | Value |
| --- | --- |
| **Owner(s)** | Omar Mustafa, Mariam |
| **Sources (link, license, download date)** | Active Model C corpus (3 courses, 40 lecture decks): Operating Systems (`os`, `course_id=2`, 12 decks — CPSC 457 / Silberschatz, Galvin & Gagne 8th Ed.), Embedded Systems (`embedded_systems`, `course_id=4`, 8 decks — Mansoura Univ. Embedded Systems & AVR ATmega32 lectures), Software Engineering (`software`, `course_id=5`, 20 decks — 11 original + 9 Sommerville/SE decks across SDLC, Agile/Scrum, SRS, Business Models, Project Mgmt, UML, UI Design, Docs, QA/Bugs, Testing, GoF Patterns, Architecture & ORM). Legacy `ds` (`1`) and `ai` (`3`) taxonomy entries remain in `db/seed/course_topics_seed.json` for DB/API compatibility. |
| **Final dataset file(s)** | `ml/data/processed/topics/topics_processed_v2.parquet` |
| **Rows / hours / chunks** | 2,011 raw slide extractions -> 1,832 cleaned, app-shaped chunks (`526` `os` `human_verified`; `1,306` `embedded_systems`+`software` `draft_pending_review`) |
| **Splits (train / validation / test)** | Train: 1,281 chunks (69.9%) \| Validation: 277 chunks (15.1%) \| Test: 274 chunks (15.0%) |
| **Split rule** | Deterministic group split strictly by `lecture_id` (`seed=42`, stratified per course). Zero lecture overlap and zero cross-split duplicates (`< 0.90` MinHash similarity). |

---

## 1. Cleaning steps

Reproduced from `ml/topics/cleaning_log.csv` via `ml_core.cleaning_log.CleaningLog`:

| Step | Rows Before | Rows After | Delta | Reason |
| --- | --- | --- | --- | --- |
| `remove_repeating_headers` | 2011 | 2011 | 0 | Drop lines repeating on >50% of a lecture's slides |
| `remove_metadata` | 2011 | 2011 | 0 | Drop standalone page numbers, URLs, emails, copyright notices |
| `remove_ocr_garbage` | 2011 | 2011 | 0 | Drop OCR noise lines with <50% valid letters |
| `normalize_for_training` | 2011 | 2011 | 0 | Apply shared Arabic diacritic/tatweel stripping & Latin normalization |
| `anonymize_names` | 2011 | 2011 | 0 | Detect instructor names following academic titles (`Dr.`, `Dr-`, `Prof.`, `Eng.`, `د.`, `أ.د.`, `ا.د.`, `م.`, `(ال)دكتور`, `(ال)أستاذ دكتور`) and replace with `P1`, `P2`... |
| `filter_short_chunks` | 2011 | 1841 | -170 | Drop title, agenda, and transition slide chunks with fewer than 5 words |
| `deduplicate_chunks` | 1841 | 1832 | -9 | Remove exact duplicates and near-duplicates (>=90% MinHash similarity) |
| `tag_language` | 1832 | 1832 | 0 | Tag language as `ar`, `en`, or `mixed` (`1830` `en`, `2` `mixed`) |

---

## 2. Model Baseline & Annotation Quality

- **Inter-Annotator Agreement (Issue #28, #52 / W2-18)**:
  - Sample size: 200 blind double-annotated slides (`ml/topics/label_studio_blind_200.json`, all retained `os` labels adjudicated).
  - Annotators: Mariam and Omar Mustafa (independent blind double-labeling with pre-annotations hidden).
  - Separate export files: `ml/topics/blind_labels_mariam.json` and `ml/topics/blind_labels_omar.json`.
  - Concordant pairs: 188 / 200 (observed agreement $P_o = 0.9400$).
  - Discordant pairs: 12 / 200 (fully adjudicated and documented in `docs/labeling_guide.md` §7).
  - **Cohen's Kappa ($\kappa$)**: **0.9338** (computed via `ml/topics/scripts/compute_kappa.py`, target $\ge 0.80$).
- **Classifier Stub Baseline Metrics (Issue #23 & Issue #51 — Active `v2` Corpus)**:
  - Function: `ml_core.topics.predict.classify_chunks_stub` (`TOPICS_MODEL_VERSION=stub`, routed via `ml_core.registry`)
  - Matching: Normalized TF-IDF similarity against enriched syllabus topic representations with fallback to `"other"`.
  - External config: `ml/topics/configs/topics_config.yaml` (`stub.threshold: 0.05`).
  - Circularity guard: Strict `ValueError` raised if gold labels match stub predictions identically across full splits; draft labels for courses `4` and `5` (`ml/topics/new_courses_label_review.json`) are independently slide-audited (`label_source="draft_pending_review"`).

  | Split | Slice / Course | Chunks | Accuracy | Macro-F1 |
  | --- | --- | --- | --- | --- |
  | **Validation** | **Overall (Active Courses `2, 4, 5`)** | **277** | **0.4910** | **0.2210** |
  | Validation | `os` (Course 2 — `human_verified` only) | 94 | 0.4681 | 0.1769 |
  | Validation | `embedded_systems` (Course 4 — `draft_pending_review`) | 6 | 0.6667 | 0.5833 |
  | Validation | `software` (Course 5 — `draft_pending_review`) | 177 | 0.4972 | 0.1622 |
  | **Test (Headline Verified)** | **`os` (Course 2 — `human_verified` only)** | **85** | **0.4000** | **0.1044** |
  | Test (Overall incl. draft) | All Active Courses (`2, 4, 5`) | 274 | 0.5219 | 0.1521 |
  | Test | `embedded_systems` (Course 4 — `draft_pending_review`) | 14 | 0.0714 | 0.0256 |
  | Test | `software` (Course 5 — `draft_pending_review`) | 175 | 0.6171 | 0.2509 |

---

## 3. Dataset Schema

The processed parquet table mirrors `lecture_chunks` and `Chunk` in `ml_core/schemas.py`:

| Column | Type | Nullable | Description |
| --- | --- | --- | --- |
| `chunk_id` | `str` | No | Unique slide chunk identifier (`c_<course>_l<lec>_s<slide>`) |
| `course_id` | `int` | No | Active course identifier (`2` for `os`, `4` for `embedded_systems`, `5` for `software`) |
| `lecture_id` | `int` | No | Integer lecture identifier (`course_id * 100 + lec_num`) |
| `text` | `str` | No | Cleaned and normalized slide text content |
| `slide_no` | `int` | Yes | 1-indexed slide number in lecture deck |
| `lang` | `str` | No | Language tag: `ar`, `en`, or `mixed` |
| `topic_id` | `int` | No | Syllabus topic ID from `course_topics_seed.json` (`human_verified` for `os`, `draft_pending_review` for `4`/`5`) |
| `split` | `str` | No | Group partition: `train`, `val`, or `test` |

---

## 4. Known issues

- **Formula-heavy slides**: Slides consisting almost exclusively of mathematical notation or ASCII diagrams may exhibit low letter ratios and could be dropped in Step 3 if not properly OCR'd.
- **Embedded raster text**: Low-DPI scanned slides require OCR fallback; PyMuPDF pixmap rendering is locked to 200 DPI in extraction settings to maintain high OCR fidelity.
