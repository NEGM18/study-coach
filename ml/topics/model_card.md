# Model Card — topics (Model C: Lecture Topic Classifier `topics_model_v1`)

| Field | Value |
| --- | --- |
| **Model / Version** | `topics_model_v1` (registered in `ml_core.registry` as `"v1"` via `TOPICS_MODEL_VERSION=v1`) |
| **Owner(s)** | Omar Mustafa, Mariam |
| **Architecture** | Topic-ID-agnostic pairwise ranker: `Pipeline([StandardScaler(), LogisticRegression(C=0.25, class_weight=None, max_iter=1000)])` with domain-normalized neighbor smoothing (`smoothing_alpha=0.75`, `neighbor_weight=0.70`, `normalize_domain_probs=True`, local unsmoothed `"other"`, raw domain fallback guard) |
| **Feature Pipeline** | `ml_core.topics.features.TopicPairwiseFeaturizer` (`69` leak-free pairwise features fitted strictly on `train` texts + static curriculum descriptions/keywords, with PDF ligature unfolding, word-boundary keyword matching, structural `"other"` cues, TF-IDF/SVD/lexical signals, and frozen `intfloat/multilingual-e5-small` topic/title/description cosine + relative signals using `"passage: "` / `"query: "` prefixes, `batch_size=32`, and `@functools.cache`) |
| **Artifact Location** | `ml/data/models/topics_model_v1/` (`model.joblib` ~15.3 MB + bundled offline `e5_encoder/` ~465.6 MB, tracked via DVC, gitignored) |
| **Dataset Used** | `ml/data/processed/topics/topics_processed_v2.parquet` (`1,832` active chunks: `1,281` train / `277` val / `274` test across `40` decks in courses `2` `os`, `4` `embedded_systems`, `5` `software`) |
| **Inference Latency** | **1.7223s** warm CPU per 40-chunk lecture on held-out test (`1.4916s` on val; budget `< 5.0s`, E5 encoder loaded strictly from bundled `e5_encoder/` with `local_files_only=True` + `@functools.cache`) |

---

## 1. Validation Benchmark Across 4 Classifiers (E5 + Curriculum Enrichment + Normalized Smoothing, Train -> Val)

All 4 candidate classifiers shared the exact same `69`-feature `TopicPairwiseFeaturizer` (TF-IDF + SVD + word-boundary lexical + structural cues + frozen `intfloat/multilingual-e5-small`), `StandardScaler` inside `Pipeline` / `CalibratedClassifierCV`, `GroupKFold(by=lecture_id)` CV tuning on `train`, and `(other_threshold, smoothing_alpha)` calibration strictly on `val` (`seed=42`, `normalize_domain_probs=True`).

| Model Candidate | Best Params (`GroupKFold` CV) | `other` Thr | `alpha` | Train Acc | Train F1 | Val Acc | Val Macro-F1 | Gap (F1) | OS Val Acc / F1 | 40c CPU (s) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: |
| `random_forest` | `n_estimators=150, max_depth=10, min_samples_leaf=20, balanced` | 0.00 | 0.75 | 0.8993 | 0.6808 | 0.7942 | 0.4540 | 0.2267 *(warn)* | **0.7128** / 0.4445 | 2.0774 |
| **`logistic_regression` (*)** | `C=0.25, class_weight=null` | **0.00** | **0.75** | 0.8540 | 0.6399 | **0.8123** | **0.5170** | **0.1229** | 0.6915 / 0.4567 | 1.4916 |
| `linear_svc_calibrated` | `C=0.5, sigmoid, class_weight=null` | 0.00 | 0.65 | 0.8454 | 0.6340 | 0.8014 | 0.4879 | 0.1461 | 0.6915 / 0.3991 | **1.3923** |
| `mlp_classifier` | `hidden=(32,16), alpha=1.0` | 0.35 | 0.75 | 0.8400 | 0.6646 | 0.7834 | 0.5020 | 0.1626 *(warn)* | 0.6809 / **0.5016** | 1.4114 |

* **Selection Criterion:** Non-overfitting (`GapF1 <= 0.15`), highest validation Macro-F1 (`0.5170`), highest validation Accuracy (`0.8123`), and low Train–Val gap (`0.1229`).
* **`topics_config.yaml` Settings:** `v1.threshold: 0.00`, `v1.smoothing_alpha: 0.75`, `v1.neighbor_weight: 0.70`, `v1.normalize_domain_probs: true`.

---

## 2. Held-Out Test Set Evaluation (`evaluate.py` — Run Once on `n=274`)

Evaluated strictly once on the untouched `test` partition (`274` chunks across `6` held-out lectures), comparing `TOPICS_MODEL_VERSION=stub` vs `TOPICS_MODEL_VERSION=v1` routed via `ml_core/registry.py`.

Because `189` of the `274` test chunks (`courses 4 & 5`) currently have `draft_pending_review` labels rather than adjudicated `human_verified` labels, **the human-verified OS slice (`n=85`) is reported alongside overall metrics as the headline verified test result**:

| Evaluation Slice | N | Label Status | Stub Acc / Macro-F1 | E5 `v1` Acc / Macro-F1 | `v1` vs Stub |
| --- | ---: | --- | --- | --- | --- |
| **Headline: OS (`course_id=2`)** | **85** | **`human_verified`** | 0.4000 / 0.1044 | **0.8353 / 0.4170** | **+43.53 Acc / +31.26 F1** |
| *Overall Active Courses (`2, 4, 5`)* | *274* | *85 verified + 189 draft* | *0.5219 / 0.1521* | ***0.8394 / 0.5133*** | *+31.75 Acc / +36.12 F1* |
| `embedded_systems` (`course_id=4`) | 14 | `draft_pending_review` | 0.0714 / 0.0256 | **0.4286 / 0.3889** | **+35.72 Acc / +36.33 F1** |
| `software` (`course_id=5`) | 175 | `draft_pending_review` | 0.6171 / 0.2509 | **0.8743 / 0.6718** | **+25.72 Acc / +42.09 F1** |

*(Runtime guarantee: `sentence-transformers>=3.0` is declared in the `topics` runtime extra in `pyproject.toml`, and `e5_encoder/` is bundled in `ml/data/models/topics_model_v1/` via DVC so inference runs offline without Hugging Face downloads. If `TOPICS_MODEL_VERSION=v1` is configured and weights, config, or dependencies are missing or broken, `classify_chunks_v1` fails loudly instead of silently degrading to the stub.)*

---

## 3. Zero Data Leakage & Database Alignment Verification

* **Lecture Disjointness (`assert_zero_lecture_overlap`):** `train`, `val`, and `test` share zero `lecture_id` values (`40` decks across courses `2, 4, 5`).
* **Near-Duplicate Barrier (`assert_zero_cross_split_duplicates`):** Zero exact text duplicates or MinHash Jaccard `>= 0.90` pairs across any two splits.
* **Test Isolation:** `ml/topics/scripts/train.py` discards `split == "test"` immediately upon loading `topics_processed_v2.parquet`, verified by bit-identity testing (`test_train_pipeline_never_depends_on_test_split`).
* **Frozen Pretrained E5 Encoders:** `intfloat/multilingual-e5-small` weights are frozen (`batch_size=32`, `"passage: "` / `"query: "` formatting, never fine-tuned on `val`/`test`). Within-lecture neighbor smoothing strictly operates inside individual `(course_id, lecture_id)` slide sequences, keeps `"other"` local to each slide, and preserves raw domain fallback guards.
* **Metadata Invariance:** Pairwise features never encode `topic_id`, `chunk_id`, `lecture_id`, `slide_no`, filenames, or `label_source` (`test_pairwise_features_ignore_metadata_and_topic_ids`).
* **DB Migration & Seed Alignment:** New numbered SQL migration `db/migrations/0003_add_embedded_software_topics.sql` and regenerated `db/seed/course_topics_seed.sql` add courses `4` & `5` + their 24 topics while keeping `0001_init.sql` untouched and legacy `ds` (`1`) / `ai` (`3`) intact.

---

## 4. Known Limitations & Data-Backed Next Steps (Model C v2)

1. **Remaining Adjacent-Topic & Zero-Shot Course Overlap:** Top held-out test confusions after the `v1` improvements are semantically adjacent lecture boundaries (`8x` `204` CPU Scheduling Algorithms -> `203` Threads and Concurrency; `6x` `402` Programmable Embedded HW/SW Architecture -> `401` Embedded Systems Fundamentals) and short `"other"` title/outline slides in `software` (`8x` `513 other` -> `503` Requirements Engineering; `6x` `513 other` -> `501` SDLC).
2. **Human Label Adjudication:** Review & promote the `1,306` `draft_pending_review` chunks (including the `189` test chunks in courses `4` & `5`) in `ml/topics/new_courses_label_review.json` to `human_verified` with team sign-off.
3. **Additional Arabic/Mixed Lecture Diversity:** Include multi-deck courses containing native Arabic slides alongside code/English decks to utilize `multilingual-e5-small` cross-lingual representations further.
